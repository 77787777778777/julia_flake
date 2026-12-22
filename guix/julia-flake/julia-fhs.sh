#!@bash@/bin/bash
# Run a program in a file system laid out like a common distribution's.
#
# Julia and most of what its packages download are generic Linux binaries:
# they want /lib64/ld-linux-x86-64.so.2 and find libraries through
# /etc/ld.so.cache.  This gives them both, in a mount namespace of their own,
# and leaves everything else of the host (home, devices, network, processes)
# as it is.
#
#   julia-fhs PROGRAM [ARG...]
#
# JULIA_FHS_DRIVER_PATH  directories to look for the NVIDIA driver in, before
#                        the usual ones (separated by colons)
trap '' ALRM                    # see packages.scm
set -euo pipefail
shopt -s nullglob dotglob

fhs=@fhs@
ld_cache=@ld-cache@

if (( $# == 0 )); then
    echo "usage: julia-fhs PROGRAM [ARG...]" >&2
    exit 64
fi

# Already inside, for instance when a notebook starts `julia'.
if [[ -e /.julia-fhs ]]; then
    exec "$@"
fi

# The depot: JULIA_DEPOT_PATH if it is set; else the nearest .julia from the
# current directory upwards (in a checkout of this flake it is made at the
# top); else Julia's own default, ~/.julia.  The empty entry at the end stands
# for the depots that come with Julia, which hold the compiled standard
# library.
if [[ -z ${JULIA_DEPOT_PATH:-} ]]; then
    dir=$PWD
    while [[ -n $dir ]]; do
        if [[ -d $dir/.julia || -e $dir/guix/julia-flake/julia-fhs.sh ]]; then
            export JULIA_DEPOT_PATH="$dir/.julia:"
            break
        fi
        dir=${dir%/*}
    done
fi

# So that a program in here finds this Julia, not another one.
export PATH="@out@/bin:$PATH"

args=()

# The host's top-level directories, except those that the FHS replaces.
for entry in /*; do
    case ${entry#/} in
        bin | sbin | lib | lib32 | lib64 | usr | etc | dev) ;;
        *)
            if [[ -L $entry ]]; then
                args+=(--symlink "$(@coreutils@/bin/readlink "$entry")" "$entry")
            else
                args+=(--bind-try "$entry" "$entry")
            fi
            ;;
    esac
done

args+=(
    --dev-bind /dev /dev
    --ro-bind "$fhs" /usr
    --symlink usr/bin /bin
    --symlink usr/sbin /sbin
    --symlink usr/lib /lib
    --symlink usr/lib /lib64
    --file 9 /.julia-fhs
)

# /etc is the host's, entry by entry: the links follow files that are
# replaced while we run, such as resolv.conf.
args+=(--bind /etc /.host-etc --dir /etc)
for entry in /etc/*; do
    case ${entry#/etc/} in
        ld.so.cache | ld.so.conf | ld.so.conf.d) ;;
        *) args+=(--symlink "/.host-etc/${entry#/etc/}" "$entry") ;;
    esac
done
args+=(--ro-bind "$ld_cache" /etc/ld.so.cache)
[[ -e /etc/fonts ]] || args+=(--symlink /usr/etc/fonts /etc/fonts)

# The NVIDIA driver must be the one of the running kernel module, so it is the
# host's.  Only its own libraries are made visible: the directory they are in
# is a whole system profile, whose other libraries would shadow Julia's.
IFS=: read -ra driver_path <<< "${JULIA_FHS_DRIVER_PATH:-}"
for dir in "${driver_path[@]}" \
           /run/current-system/profile/lib \
           /run/opengl-driver/lib \
           /usr/lib/x86_64-linux-gnu /usr/lib64 /usr/lib; do
    if [[ -n $dir && -e $dir/libcuda.so.1 ]]; then
        args+=(--dir /.nvidia)
        for library in "$dir"/lib{cuda,nvcuvid,nvoptix,nvidia-,GLX_nvidia,EGL_nvidia,GLESv1_CM_nvidia,GLESv2_nvidia}*.so*; do
            args+=(--symlink "$(@coreutils@/bin/readlink -f "$library")" \
                             "/.nvidia/${library##*/}")
        done
        export LD_LIBRARY_PATH="/.nvidia${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
        break
    fi
done

# bwrap stays around as the program's parent.  Ctrl-C reaches both, and must
# not end bwrap while the program goes on (a REPL only stops the computation),
# so bwrap ignores it and the program gets the default back.  If bwrap itself
# is killed, the program is told to end rather than left behind.
trap '' INT QUIT
exec @bubblewrap@/bin/bwrap "${args[@]}" --remount-ro / --chdir "$PWD" -- \
     @exec@/bin/julia-fhs-exec "$@" 9< /dev/null
