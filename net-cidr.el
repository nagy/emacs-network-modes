;;; net-cidr.el --- Inspect CIDR prefixes  -*- lexical-binding: t; -*-

;; Copyright (C) 2026  Daniel Nagy

;; Author: Daniel Nagy
;; Version: 0.1.0
;; Keywords: tools, network
;; URL: https://github.com/nagy/emacs-network-modes

;; This file is not part of GNU Emacs.

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU Affero General Public License as
;; published by the Free Software Foundation, either version 3 of the
;; License, or (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU Affero General Public License for more details.

;; You should have received a copy of the GNU Affero General Public
;; License along with this program.  If not, see
;; <https://www.gnu.org/licenses/>.

;;; Commentary:

;; `net-cidr-mode' displays one IPv4 or IPv6 prefix: the network and
;; last address, the netmask and wildcard, the host count, the reverse
;; DNS zone, and the special-purpose blocks that contain the prefix.
;;
;; The special-purpose data comes from the IANA registries that
;; `net-ip-mode' also reads:
;;
;;   iana-ipv4-special-registry-1.csv
;;   iana-ipv6-special-registry-1.csv
;;
;; The Nix package pins both files and points the options at them.
;; Without the files the mode falls back to the built-in table in
;; net-ip.el, so the privacy and documentation classifications keep
;; working offline.
;;
;; Entry points:
;;
;;   M-x net-cidr-inspect      - inspect a prefix

;;; Code:

(require 'cl-lib)
(require 'net-ip)
(require 'net-mode)
(require 'seq)

(defvaralias 'net-cidr-registry-file 'net-ip-registry-file)
(defvaralias 'net-cidr-registry-file-v6 'net-ip-registry-file-v6)

;;; Parsing

(defun net-cidr-parse (string)
  "Parse STRING as a CIDR prefix.
Return a plist with :version, :prefix, :value, :network, :last and
:bits, or nil."
  (when (and (stringp string)
             (string-match "\\`\\([^/[:space:]]+\\)/\\([0-9]+\\)\\'" (string-trim string)))
    (let* ((text (string-trim string))
           (address (match-string 1 text))
           (prefix (string-to-number (match-string 2 text)))
           (parsed (net-ip-parse address))
           (version (plist-get parsed :version))
           (bits (and version (net-ip--bits version))))
      (when (and parsed (<= 0 prefix bits))
        (let* ((host-bits (- bits prefix))
               (mask (ash (1- (ash 1 prefix)) host-bits))
               (network (logand (plist-get parsed :value) mask))
               (size (ash 1 host-bits)))
          (list :version version
                :prefix prefix
                :value (plist-get parsed :value)
                :network network
                :last (+ network (1- size))
                :bits bits))))))

(defun net-cidr-canonical (parsed)
  "Return the canonical string of the parsed prefix PARSED."
  (declare (pure t) (side-effect-free t))
  (format "%s/%d"
          (net-ip-format (plist-get parsed :network)
                         (plist-get parsed :version))
          (plist-get parsed :prefix)))

(defun net-cidr-reverse-zone (network prefix version)
  "Return the reverse DNS zone of NETWORK with PREFIX bits of VERSION.
Return nil when PREFIX is not aligned to a whole label."
  (let* ((step (if (= version 4) 8 4))
         (labels (/ prefix step)))
    (when (and (> labels 0) (zerop (% prefix step)))
      (let* ((full (net-ip-reverse-dns network version))
             ;; Drop the "in-addr.arpa" or "ip6.arpa" tail; the zone
             ;; uses the most significant labels, which sit at the end of
             ;; the reversed list of nibbles or octets.
             (core (butlast (split-string full "\\.") 2))
             (zone (last core labels)))
        (concat (mapconcat #'identity zone ".")
                (if (= version 4) ".in-addr.arpa" ".ip6.arpa"))))))

;;; Registry

(defun net-cidr-registry-entries (version)
  "Return the special-purpose registry entries of VERSION.
Return nil when the matching CSV file is not available."
  (net-ip-registry-entries version))

(defun net-cidr-matching-entries (parsed)
  "Return the registry entries that contain the prefix PARSED.
Use the IANA CSV when it exists and the built-in table otherwise.
The narrowest entry comes first."
  (net-ip-matching-blocks (plist-get parsed :network)
                          (plist-get parsed :version)
                          (plist-get parsed :last)))

;;; Report

(defun net-cidr-report (prefix)
  "Return the report of the CIDR PREFIX.
The report holds the fields that the buffer shows and the RDAP
identity of the prefix.  `net--render-report' renders it, and
`net-json-view' encodes it."
  (let* ((parsed (net-cidr-parse prefix))
         (version (plist-get parsed :version))
         (length (plist-get parsed :prefix))
         (bits (plist-get parsed :bits))
         (network (plist-get parsed :network))
         (last (plist-get parsed :last))
         (host-bits (- bits length))
         (total (ash 1 host-bits))
         (mask (ash (1- (ash 1 length)) host-bits))
         (matches (net-cidr-matching-entries parsed))
         (best (car matches))
         (csv (net-cidr-registry-entries version))
         (csv-file (if (= version 4)
                       net-ip-registry-file
                     net-ip-registry-file-v6))
         (private (net-ip-private-range-p network last version))
         (network-text (net-ip-format network version))
         (last-text (net-ip-format last version))
         (zone (net-cidr-reverse-zone network length version))
         (broadcast (and (= version 4) (<= length 30)))
         (name (if best
                   (plist-get best :name)
                 "Global unicast (no special-purpose block)"))
         (source-text (if csv
                          "IANA special-purpose registry CSV"
                        (concat "built-in table (set "
                                "`net-ip-registry-file' for IANA data)")))
         (usable (if (= version 4)
                     (cond ((<= length 30) (- total 2))
                           ((= length 31) 2)
                           (t 1))
                   total))
         (related nil))
    (when (> length 0)
      (let ((prefix-text (format "%s/%d" network-text (1- length))))
        (push (list
               :rows (list (net--link-row
                            (format "Parent /%d" (1- length))
                            'cidr :prefix prefix-text))
               :json-extra (list :role "parent"))
              related)))
    (when (< length bits)
      (let* ((child-size (ash 1 (1- (- bits length))))
             (lower (format "%s/%d" network-text (1+ length)))
             (upper (format "%s/%d"
                            (net-ip-format (+ network child-size) version)
                            (1+ length))))
        (push (list
               :rows (list (net--link-row
                            (format "Lower /%d" (1+ length))
                            'cidr :prefix lower))
               :json-extra (list :role "lower"))
              related)
        (push (list
               :rows (list (net--link-row
                            (format "Upper /%d" (1+ length))
                            'cidr :prefix upper))
               :json-extra (list :role "upper"))
              related)))
    (list
     :summary (format "IPv%d, %s" version
                      (if best (plist-get best :name) "global unicast"))
     :rdap-type "ip"
     :rdap-key network-text
     :rdap (list :objectClassName "ip network"
                 :ipVersion (format "v%d" version)
                 :startAddress network-text
                 :endAddress last-text)
     :sections
     (delq nil
           (list
            (list :json :prefix :heading "Prefix"
                  :rows
                  (delq nil
                        (list (net--field-row
                               "Prefix" :cidr
                               (net-cidr-canonical parsed))
                              (net--field-row
                               "Version" :version
                               (format "IPv%d" version))
                              (net--link-row
                               "Network address" 'ip :networkAddress
                               network-text)
                              (net--link-row
                               "Last address" 'ip :lastAddress last-text)
                              (net--field-row
                               "Netmask" :netmask
                               (if (= version 4)
                                   (net-ip-format mask 4)
                                 (net-ip--format-ipv6-full mask)))
                              (when (= version 4)
                                (net--field-row
                                 "Wildcard" :wildcard
                                 (net-ip-format
                                  (logand (lognot mask) #xffffffff) 4)))
                              (net--field-row "Host bits" :hostBits
                                              host-bits)
                              (net--field-row
                               "Total addresses" :totalAddresses total)
                              (net--field-row
                               "Usable hosts" :usableHosts usable)
                              (when broadcast
                                (net--field-row
                                 "Broadcast address" :broadcastAddress
                                 last-text)))))
            (list :json :classification :heading "Classification"
                  :rows
                  (append
                   (if (null matches)
                       (list (net--field-row "Registry" :name name))
                     (append
                      (list (net--field-row "Registry" :name name)
                            (net--field-row
                             "Reference" :rfc
                             (plist-get best :rfc)))
                      (when (plist-get best :source)
                        (list
                         (net--field-row
                          "Valid source" :validSource
                          (net--flag (plist-get best :source))
                          (plist-get best :source))
                         (net--field-row
                          "Valid destination" :validDestination
                          (net--flag (plist-get best :destination))
                          (plist-get best :destination))
                         (net--field-row
                          "Forwardable" :forwardable
                          (net--flag (plist-get best :forwardable))
                          (plist-get best :forwardable))
                         (net--field-row
                          "Globally reachable" :globallyReachable
                          (net--flag (plist-get best :global))
                          (plist-get best :global))))))
                   (list
                    (net--field-row
                     "Private" :private
                     (if private t :json-false)
                     (if private
                         (if (= version 4)
                             "yes (RFC 1918)"
                           "yes (RFC 4193)")
                       "no"))
                    (net--text-row
                     "Data source" :source source-text
                     (when csv csv-file)))))
            (when (> (length matches) 1)
              (list :json :containingBlocks :heading "Containing Blocks"
                    :records
                    (mapcar (lambda (entry)
                              (let ((entry-name (plist-get entry :name))
                                    (cidr (plist-get entry :cidr)))
                                (list
                                 :rows (list (net--link-row
                                              (or entry-name cidr)
                                              'cidr :cidr cidr))
                                 :json-extra
                                 (list :name entry-name))))
                            matches)))
            (when related
              (list :json :related :heading "Related"
                    :records (nreverse related)))
            (list :json :reverseDns :heading "Reverse DNS"
                  :rows
                  (list (net--field-row
                         "Zone" :zone zone
                         (or zone
                             "not aligned to a label boundary")))))))))

(defun net-cidr--display ()
  "Render the CIDR prefix in the current buffer."
  (net--render-report (net-cidr-report net--value)))

;;; Mode and entry points

(define-derived-mode net-cidr-mode net-mode "Net CIDR"
  "Major mode for inspecting one CIDR prefix.
\\{net-mode-map}"
  :interactive nil)

;;;###autoload
(defun net-cidr-inspect (prefix)
  "Inspect the CIDR PREFIX in a `net-cidr-mode' buffer."
  (interactive
   (list (or (when-let* ((bounds (bounds-of-thing-at-point 'net-cidr)))
               (buffer-substring-no-properties (car bounds) (cdr bounds)))
             (read-string "CIDR prefix: "))))
  (let ((parsed (net-cidr-parse prefix)))
    (unless parsed
      (user-error "Not a CIDR prefix: %s" prefix))
    (net-display 'cidr (net-cidr-canonical parsed)
                 #'net-cidr-mode #'net-cidr--display)))

(defun net-cidr--sniff (string)
  "Return the canonical form of STRING when it is a CIDR prefix."
  (when (and (stringp string) (string-match-p "/" string))
    (when-let* ((parsed (net-cidr-parse string)))
      (net-cidr-canonical parsed))))

(net-register-kind 'cidr
                   '(:label "CIDR"
                     :open net-cidr-inspect
                     :report net-cidr-report
                     :sniff net-cidr--sniff
                     :priority 60))

(put 'net-cidr 'bounds-of-thing-at-point
     (lambda ()
       (net--thing-bounds "0-9A-Fa-f:./" #'net-cidr-parse)))
(put 'net-cidr 'thing-at-point
     (lambda ()
       (when-let* ((bounds (bounds-of-thing-at-point 'net-cidr)))
         (buffer-substring-no-properties (car bounds) (cdr bounds)))))

(provide 'net-cidr)
;;; net-cidr.el ends here
