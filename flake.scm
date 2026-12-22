;; The goonix flake of this repository, beside the Nix one (flake.nix).
;;
;;   guix run .#pluto                 Pluto, in the browser
;;   guix run .#pluto -- nb.jl        the same, with a notebook open
;;   guix shell .#default             a shell with julia, pluto and julia-fhs
;;   guix run .#julia -- ARG...       Julia alone
;;
;; Packages and notebooks bring their own CUDA toolkit, as CUDA.jl wants it;
;; only the driver is the host's, and it is looked for when Julia starts
;; (guix/julia-flake/julia-fhs.sh).
(flake
 (format 1)
 (description "Julia with CUDA and Pluto")
 (modules "guix")
 (inputs)
 (outputs
  (lambda (in)
    (use-modules (guix gexp)
                 (gnu packages build-tools)
                 (gnu packages cmake)
                 (julia-flake packages))

    (define pluto-command
      (pluto (file-append (local-file (source-set in
                                                  "pluto/Project.toml"
                                                  "pluto/Manifest.toml"
                                                  "pluto/launch.jl")
                                      "pluto-environment"
                                      #:recursive? #t)
                          "/pluto")))

    `((packages
       (default . ,pluto-command)
       (pluto . ,pluto-command)
       (julia . ,julia-fhs)
       (julia-bin . ,julia-bin))
      (apps
       (default . ,pluto-command)
       (pluto . ,pluto-command)
       (julia . ,julia-fhs))
      (shells
       (default . ,(shell
                    (packages (list julia-fhs pluto-command
                                    cmake ninja)))))))))
