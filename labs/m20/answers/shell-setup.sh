alias k=kubectl

if [ -n "${ZSH_VERSION:-}" ]; then
  (( $+functions[compdef] )) || { autoload -Uz compinit && compinit -i -D 2>/dev/null; }
  source <(kubectl completion zsh) 2>/dev/null && compdef k=kubectl 2>/dev/null
elif [ -n "${BASH_VERSION:-}" ]; then
  source <(kubectl completion bash) 2>/dev/null && complete -o default -F __start_kubectl k 2>/dev/null
fi

export VIMINIT='set expandtab tabstop=2 shiftwidth=2'
