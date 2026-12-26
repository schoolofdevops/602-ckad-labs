# labs/m1/shell-settings.sh: the shell settings for the practice day.
# Load them into your current terminal with:  source shell-settings.sh
# They last until you close the terminal. They change no file in your home folder. To drop the vim settings, run:  unset VIMINIT

# 1. The short name for kubectl.
alias k=kubectl

# 2. Completion: Tab finishes `k get no` as `k get nodes`, and the alias gets it too.
if [ -n "${ZSH_VERSION:-}" ]; then
  (( $+functions[compdef] )) || { autoload -Uz compinit && compinit -i -D 2>/dev/null; }
  source <(kubectl completion zsh) 2>/dev/null && compdef k=kubectl 2>/dev/null
elif [ -n "${BASH_VERSION:-}" ]; then
  source <(kubectl completion bash) 2>/dev/null && complete -o default -F __start_kubectl k 2>/dev/null
fi

# 3. vim for YAML: the Tab key writes two spaces, and an indent is two spaces.
export VIMINIT='set expandtab tabstop=2 shiftwidth=2'
