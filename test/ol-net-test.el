;;; ol-net-test.el --- ERT tests for ol-net  -*- lexical-binding: t; -*-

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

;; ERT tests for the Org link integration.  Shared fixtures live in
;; `network-modes-test-helper.el'.

;;; Code:

(require 'network-modes-test-helper)
(require 'ol-net)

(ert-deftest ol-net-test-kind-links ()
  "The Org link types follow the registered kinds."
  (should (org-link-get-parameter "net" :follow))
  (dolist (entry net-kinds)
    (let ((type (format "net-%s" (car entry))))
      (should (org-link-get-parameter type :follow))
      (should (org-link-get-parameter type :store)))))

(provide 'ol-net-test)
;;; ol-net-test.el ends here
