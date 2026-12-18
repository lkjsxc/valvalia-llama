# Sourced from the repository root by test.sh and reproduce.sh.
toolchain=$PWD/target/velvalia
compiler=$toolchain/target/velvalia
library=$toolchain/library
pin=$(cat velvalia.rev)
if [[ ! -x $compiler || $(git -C "$toolchain" rev-parse HEAD) != "$pin" ]]; then
    echo 'Run sh scripts/setup.sh to bootstrap the pinned compiler.' >&2
    exit 1
fi
