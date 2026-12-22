;;; Julia as upstream builds it, in a file system layout it can run in.

(define-module (julia-flake packages)
  #:use-module (guix build-system copy)
  #:use-module (guix build-system gnu)
  #:use-module (guix build-system trivial)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix profiles)
  #:use-module ((guix utils) #:select (cc-for-target version-major+minor))
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages fontutils)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages gl)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages virtualization)
  #:use-module (gnu packages xdisorg)
  #:use-module (gnu packages xorg)
  #:export (julia-bin
            julia-fhs
            pluto))

;; Upstream's binary, unmodified: changing its libraries would invalidate the
;; compiled standard library that comes with it.  goonix's own Julia is 1.8,
;; too old for Pluto and CUDA.jl.
(define julia-bin
  (package
    (name "julia-bin")
    (version "1.13.5")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://julialang-s3.julialang.org/bin/linux/x64/"
                           (version-major+minor version)
                           "/julia-" version "-linux-x86_64.tar.gz"))
       (sha256
        (base32 "1lfaibndc8gcl34xijga4ii131qgk2vfx0fi27vjqk8pwh8bahry"))))
    (build-system copy-build-system)
    (arguments
     (list #:strip-binaries? #f
           #:validate-runpath? #f
           #:phases
           #~(modify-phases %standard-phases
               (delete 'patch-source-shebangs)
               (delete 'patch-shebangs)
               (delete 'make-dynamic-linker-cache))))
    (supported-systems '("x86_64-linux"))
    (home-page "https://julialang.org/")
    (synopsis "Julia, upstream's binary")
    (description
     "The Julia programming language as built by its developers.  It needs the
file system layout that @code{julia-fhs} provides.")
    (license license:expat)))

;; What is in /usr of the namespace.  The libraries are for downloaded
;; programs that expect them from the distribution; Julia's packages bring
;; most of their own, and those come first.
(define fhs-root
  (profile
   (name "julia-fhs-root")
   (hooks '())
   (locales? #f)
   (content
    (packages->manifest
     (list (@@ (gnu packages base) glibc-for-fhs) ;reads /etc/ld.so.cache
           bash
           coreutils
           (list gcc "lib")
           zlib
           fontconfig
           freetype
           glib
           libglvnd
           mesa
           libx11
           libxcursor
           libxext
           libxi
           libxinerama
           libxkbcommon
           libxrandr
           libxrender)))))

(define fhs-ld-cache
  (computed-file
   "julia-fhs-ld.so.cache"
   (with-imported-modules '((guix build utils))
     #~(begin
         (use-modules (guix build utils))
         (call-with-output-file "ld.so.conf"
           (lambda (port)
             (display (string-append #$fhs-root "/lib\n") port)))
         (invoke #$(file-append (@@ (gnu packages base) glibc-for-fhs)
                                "/sbin/ldconfig")
                 "-X" "-i" "-f" "ld.so.conf" "-C" #$output)))))

(define julia-fhs-exec
  (package
    (name "julia-fhs-exec")
    (version "1")
    (source (local-file "exec.c"))
    (build-system gnu-build-system)
    (arguments
     (list #:tests? #f                  ;tests/launcher.py covers it
           #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (replace 'build
                 (lambda _
                   (invoke #$(cc-for-target) "-O2" "-Wall" "-Werror"
                           "-o" "julia-fhs-exec" #$source)))
               (replace 'install
                 (lambda _
                   (install-file "julia-fhs-exec"
                                 (string-append #$output "/bin")))))))
    (home-page "https://julialang.org/")
    (synopsis "Helper of julia-fhs")
    (description "This program starts what @command{julia-fhs} runs.")
    (license license:expat)))

;; `guix run' sets an alarm and becomes the program without taking it back, so
;; that a second later SIGALRM ends what does not expect it.  Hence the first
;; line of these commands.
(define julia-fhs
  (package
    (name "julia-fhs")
    (version (package-version julia-bin))
    (source (local-file "julia-fhs.sh"))
    (build-system trivial-build-system)
    (arguments
     (list #:modules '((guix build utils))
           #:builder
           #~(begin
               (use-modules (guix build utils))
               (let* ((bin (string-append #$output "/bin"))
                      (launcher (string-append bin "/julia-fhs"))
                      (julia (string-append bin "/julia")))
                 (mkdir-p bin)
                 (copy-file #$source launcher)
                 (substitute* launcher
                   (("@out@") #$output)
                   (("@bash@") #$bash-minimal)
                   (("@coreutils@") #$coreutils-minimal)
                   (("@bubblewrap@") #$bubblewrap)
                   (("@exec@") #$julia-fhs-exec)
                   (("@fhs@") #$fhs-root)
                   (("@ld-cache@") #$fhs-ld-cache))
                 (chmod launcher #o555)
                 (call-with-output-file julia
                   (lambda (port)
                     (format port "#!~a/bin/bash~%trap '' ALRM~%\
exec ~a ~a \"$@\"~%"
                             #$bash-minimal launcher
                             #$(file-append julia-bin "/bin/julia"))))
                 (chmod julia #o555)))))
    (supported-systems (package-supported-systems julia-bin))
    (home-page "https://julialang.org/")
    (synopsis "Julia, with what its downloaded packages need to run")
    (description
     "This package provides @command{julia}, and @command{julia-fhs}, which
runs any program the way @command{julia} runs: with the file system layout of
a common distribution and the NVIDIA driver of the host.")
    (license license:expat)))

(define (pluto environment)
  "Return a package with the command 'pluto', which runs the Pluto of
ENVIRONMENT: a directory with Project.toml, Manifest.toml and launch.jl.
Julia installs what the manifest names into its depot on the first run."
  (package
    (name "pluto")
    (version (package-version julia-bin))
    (source environment)
    (build-system trivial-build-system)
    (arguments
     (list #:modules '((guix build utils))
           #:builder
           #~(begin
               (use-modules (guix build utils))
               (let* ((bin (string-append #$output "/bin"))
                      (program (string-append bin "/pluto")))
                 (mkdir-p bin)
                 (call-with-output-file program
                   (lambda (port)
                     (format port "#!~a/bin/bash~%trap '' ALRM~%\
exec ~a --startup-file=no \
--project=~a ~a/launch.jl \"$@\"~%"
                             #$bash-minimal
                             #$(file-append julia-fhs "/bin/julia")
                             #$source #$source)))
                 (chmod program #o555)))))
    (supported-systems (package-supported-systems julia-bin))
    (home-page "https://plutojl.org/")
    (synopsis "Reactive notebooks for Julia")
    (description
     "This package provides @command{pluto}, which starts the Pluto notebook
server at a pinned version.")
    (license license:expat)))
