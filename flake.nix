{
  description = "Read-only Emacs major modes for inspecting network addresses";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      # One nixpkgs closure, no duplicates.
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # The house Emacs package build, ERT run, lint gate and formatter.
    common.url = "github:nagy/common";

    # Databases.  None of them is vendored in the repository.
    #
    # A branch ref or a `latest' release moves, so `nix flake update'
    # would pull new data on every run and two builds of one commit
    # would differ.  The three inputs below name a fixed commit
    # instead, so they stay put until someone bumps them by hand.
    #
    # as-metadata: bump the `rev' to a newer commit of the default
    # branch.  Get it with:
    #   git ls-remote https://github.com/ipverse/as-metadata master
    # rev 2026-11-13.
    asMetadata = {
      url = "github:ipverse/as-metadata?rev=f8c6f2ce07bc365a6d36dbbf272ee3de12b59895";
      flake = false;
    };
    # ip-location-db: the CSV files live in the git tree, and the
    # project publishes no dated release, only the moving `latest'
    # tag.  The whole repository is 2.4 GB, so the input names one raw
    # file at a fixed commit.  Bump the hash in both URLs together and
    # take the commit of the default branch:
    #   git ls-remote https://github.com/sapics/ip-location-db main
    # rev 2026-11-13.
    geoipV4 = {
      url = "https://raw.githubusercontent.com/sapics/ip-location-db/5773e501e8ebc8abc49865b7ee6c64885ab1f4a0/user-country/user-country-ipv4.csv";
      type = "file";
      flake = false;
    };
    geoipV6 = {
      url = "https://raw.githubusercontent.com/sapics/ip-location-db/5773e501e8ebc8abc49865b7ee6c64885ab1f4a0/user-country/user-country-ipv6.csv";
      type = "file";
      flake = false;
    };
    # IEEE, IANA and iptoasn publish only the current file, with no
    # commit or dated release to point at.  They stay plain file
    # inputs: `nix flake update' moves them deliberately, and
    # flake.lock holds the hash of the copy in use.
    #
    # IEEE MAC address registries.  The five files split the vendor
    # data by assignment size, and each row names its registry.
    ieeeCid = {
      url = "https://standards-oui.ieee.org/cid/cid.csv";
      type = "file";
      flake = false;
    };
    ieeeIab = {
      url = "https://standards-oui.ieee.org/iab/iab.csv";
      type = "file";
      flake = false;
    };
    ieeeMam = {
      url = "https://standards-oui.ieee.org/oui28/mam.csv";
      type = "file";
      flake = false;
    };
    ieeeOui = {
      url = "https://standards-oui.ieee.org/oui/oui.csv";
      type = "file";
      flake = false;
    };
    ieeeOui36 = {
      url = "https://standards-oui.ieee.org/oui36/oui36.csv";
      type = "file";
      flake = false;
    };
    ianaAsn16 = {
      url = "https://www.iana.org/assignments/as-numbers/as-numbers-1.csv";
      type = "file";
      flake = false;
    };
    ianaAsn32 = {
      url = "https://www.iana.org/assignments/as-numbers/as-numbers-2.csv";
      type = "file";
      flake = false;
    };
    ianaIpv4 = {
      url = "https://www.iana.org/assignments/iana-ipv4-special-registry/iana-ipv4-special-registry-1.csv";
      type = "file";
      flake = false;
    };
    ianaIpv6 = {
      url = "https://www.iana.org/assignments/iana-ipv6-special-registry/iana-ipv6-special-registry-1.csv";
      type = "file";
      flake = false;
    };
    ianaServices = {
      url = "https://www.iana.org/assignments/service-names-port-numbers/service-names-port-numbers.csv";
      type = "file";
      flake = false;
    };
    # IP to AS number ranges.  One file per family, both sorted by
    # start address, so the reader can binary search them.
    iptoasnV4 = {
      url = "https://iptoasn.com/data/ip2asn-v4.tsv.gz";
      type = "file";
      flake = false;
    };
    iptoasnV6 = {
      url = "https://iptoasn.com/data/ip2asn-v6.tsv.gz";
      type = "file";
      flake = false;
    };
  };

  outputs =
    inputs@{
      flake-parts,
      treefmt-nix,
      common,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        treefmt-nix.flakeModule
        common.flakeModules.treefmt
        common.flakeModules.emacs
      ];

      # The json grammar the suite fontifies with is an ELF library, so every
      # output stays tied to one platform.
      systems = [ "x86_64-linux" ];

      perSystem =
        {
          pkgs,
          config,
          ...
        }:
        let
          # One data package: symlink every pinned database under a single
          # directory.  Large files already live in the store, so a symlink
          # avoids copying the 70 MB AS metadata file.
          #
          # The four range tables are packed at build time, so the Emacs readers
          # binary search fixed-width rows instead of parsing megabytes of CSV
          # and gunzipping a TSV on first use.  The raw files stay linked for
          # users who want the upstream shape.
          networkModesData =
            pkgs.runCommandLocal "network-modes-data"
              {
                meta.description = "Pinned network databases for the Emacs network modes";
                # The packer loads `net-mode.el', which needs magit-section for
                # its section tree, so the build Emacs carries that library.
                nativeBuildInputs = [
                  (pkgs.emacs-nox.pkgs.emacsWithPackages (p: [ p.magit-section ]))
                ];
              }
              ''
                mkdir -p $out
                ln -s ${inputs.asMetadata}/as.json $out/as.json
                ln -s ${inputs.geoipV4} $out/user-country-ipv4.csv
                ln -s ${inputs.geoipV6} $out/user-country-ipv6.csv
                ln -s ${inputs.ianaAsn16} $out/as-numbers-1.csv
                ln -s ${inputs.ianaAsn32} $out/as-numbers-2.csv
                ln -s ${inputs.ianaIpv4} $out/iana-ipv4-special-registry.csv
                ln -s ${inputs.ianaIpv6} $out/iana-ipv6-special-registry.csv
                ln -s ${inputs.ianaServices} $out/service-names-port-numbers.csv
                ln -s ${inputs.iptoasnV4} $out/ip2asn-v4.tsv.gz
                ln -s ${inputs.iptoasnV6} $out/ip2asn-v6.tsv.gz
                ln -s ${inputs.ieeeOui} $out/oui.csv
                ln -s ${inputs.ieeeMam} $out/mam.csv
                ln -s ${inputs.ieeeOui36} $out/oui36.csv
                ln -s ${inputs.ieeeIab} $out/iab.csv
                ln -s ${inputs.ieeeCid} $out/cid.csv
                # The PSL comes from nixpkgs, which tracks publicsuffix.org.
                ln -s ${pkgs.publicsuffix-list}/share/publicsuffix/public_suffix_list.dat \
                  $out/public_suffix_list.dat

                # The packer is Emacs Lisp, so one `bindat' description reads and
                # writes the format.  It needs the readers and the address
                # parser, and nothing else.
                cp ${./net-mode.el} net-mode.el
                cp ${./net-geo.el} net-geo.el
                cp ${./net-asn.el} net-asn.el
                cp ${./net-ip.el} net-ip.el
                cp ${./tools/pack-network-data.el} pack-network-data.el
                emacs --batch -L . -l pack-network-data.el -- \
                  --geo-v4 ${inputs.geoipV4} \
                  --geo-v6 ${inputs.geoipV6} \
                  --asn-v4 ${inputs.iptoasnV4} \
                  --asn-v6 ${inputs.iptoasnV6} \
                  --out-dir $out
              '';
        in
        {
          # Version, description, licence, homepage and maintainers come from
          # the header of network-modes.el.  The ERT suite runs inside the
          # package build, and the package is also `checks.network-modes', which
          # is what `nix flake check' gates.
          nagy.emacs = {
            enable = true;
            src = ./.;
            name = "network-modes";

            # Every mode draws its section tree with magit-section, so it is a
            # real dependency and travels with the package and its users.
            packageRequires = [ pkgs.emacsPackages.magit-section ];

            # Evil reaches the build alone: net-evil.el needs the library to
            # byte-compile and the suite tests its key bindings, while a user
            # without evil loads nothing extra.  The json grammar is for the
            # suite as well: bug bodies and JSON payloads are fontified with
            # whatever grammars the user's Emacs already has.  The aggregated
            # grammar form is the only one a wrapped Emacs can see.
            buildRequires = [
              pkgs.emacsPackages.evil
              (pkgs.emacsPackages.treesit-grammars.with-grammars (grammars: [
                grammars.tree-sitter-json
              ]))
            ];

            # One substitution pins every database option to a single store
            # path, so the Elisp default stays readable in the repository.
            postPatch = ''
              substituteInPlace net-mode.el \
                --replace-fail '(defcustom net-data-directory nil' \
                  '(defcustom net-data-directory "${networkModesData}"'
            '';

            # The modes share the short `net' prefix across files, while
            # embark-net.el and ol-net.el keep prefixes of their own.
            lint.prefixes = [
              "\\\\`net"
              "\\\\`embark-net"
              "\\\\`ol-net"
            ];

            # package-lint assumes online ELPA, so the one declared dependency
            # needs a stub entry in both package tables: installability is read
            # from `package-archive-contents' and the requirements are resolved
            # against `package-alist'.  The stub rides `package-initialize',
            # which rebuilds that state on every call.
            lint.extraEval = [
              ''
                (advice-add (quote package-initialize) :after
                  (lambda (&rest _)
                    (let ((desc (package-desc-create :name (quote magit-section) :version (quote (4 0 0)) :reqs nil :kind (quote single) :archive "stub" :summary "stub")))
                      (push (cons (quote magit-section) (list desc)) package-alist)
                      (push (cons (quote magit-section) (list desc)) package-archive-contents))))''
            ];

            # The shell is where a human inspects a buffer: magit-section is
            # already loadable through the package, and embark is only ever
            # reached through `embark-net.el' at runtime.  nix builds a
            # database bump by hand.
            devShell.extraPackages = [
              pkgs.emacsPackages.magit-section
              pkgs.emacsPackages.embark
              pkgs.nix
            ];
          };

          # The packed range tables and the Elisp decoders must agree.  This
          # check reads the real package source and the real data derivation,
          # not a fixture.
          checks.data-tables =
            pkgs.runCommandLocal "network-modes-data-tables"
              {
                nativeBuildInputs = [
                  # The readers load `net-mode.el', which needs the section
                  # library to draw a buffer.
                  (pkgs.emacs.pkgs.emacsWithPackages (p: [ p.magit-section ]))
                  # Emacs writes `~/.emacs.d' and tramp caches, so the builder
                  # needs a writable home.  The hook gives each derivation a
                  # private one, so two checks never leak state into each other.
                  pkgs.writableTmpDirAsHomeHook
                ];
                src = config.packages.network-modes.src;
              }
              ''
                cp "$src"/*.el .
                emacs --batch -L . \
                  --eval '(setq net-data-directory "${networkModesData}")' \
                  -l network-modes -l net-geo \
                  --eval '(let ((country (net-geo-country (plist-get (net-ip-parse "8.8.8.8") :value) 4))) (unless (equal country "US") (error "GeoIP v4: %S" country)))' \
                  --eval '(let ((entry (net-asn-ip-entry (plist-get (net-ip-parse "8.8.8.8") :value) 4))) (unless (equal (plist-get entry :asn) 15169) (error "ASN v4: %S" entry)))' \
                  --eval '(let ((country (net-geo-country (plist-get (net-ip-parse "2001:4860:4860::8888") :value) 6))) (unless (equal country "US") (error "GeoIP v6: %S" country)))' \
                  --eval '(let ((entry (net-asn-ip-entry (plist-get (net-ip-parse "2001:4860:4860::8888") :value) 6))) (unless (equal (plist-get entry :asn) 15169) (error "ASN v6: %S" entry)))'
                touch $out
              '';
        };
    };
}
