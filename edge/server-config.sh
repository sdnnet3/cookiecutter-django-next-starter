# Shared by the local deployment and release launchers. Never source user data.
load_server_config() {
  local file="$HOME/.config/cookiecutter-django-next-starter/server.conf"
  local line key value
  if [[ ! -f $file || -L $file || ! -O $file || $(stat -c %a "$file") != 600 ]]; then
    echo "Create a private, owner-only server configuration at $file (mode 600)." >&2
    return 1
  fi
  unset SERVER_HOST SSH_USER SSH_KEY PROTECTED_SLUG PROTECTED_DOMAIN
  while IFS= read -r line || [[ -n $line ]]; do
    [[ -z $line || $line == \#* ]] && continue
    key=${line%%=*}
    value=${line#*=}
    case "$key" in
      SERVER_HOST|SSH_USER|SSH_KEY|PROTECTED_SLUG|PROTECTED_DOMAIN) ;;
      *) echo "Unrecognized server configuration field." >&2; return 1 ;;
    esac
    if [[ $line != *=* || -z $value || -v $key ]]; then
      echo "Expected one value for each server configuration field." >&2
      return 1
    fi
    printf -v "$key" '%s' "$value"
  done < "$file"
  if [[ ! ${SERVER_HOST:-} =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*$ ||
        ! ${SSH_USER:-} =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ ||
        ! ${PROTECTED_SLUG:-} =~ ^[a-z][a-z0-9_-]{0,49}$ ||
        ! ${PROTECTED_DOMAIN:-} =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$ ||
        ! ${SSH_KEY:-} =~ ^(/|~/)[^[:cntrl:]]+$ ]]; then
    echo "Invalid or incomplete server configuration. See edge/server.conf.example." >&2
    return 1
  fi
  if [[ $SSH_KEY == '~/'* ]]; then SSH_KEY="$HOME/${SSH_KEY:2}"; fi
  if [[ ! -f $SSH_KEY || ! -r $SSH_KEY ]]; then
    echo "The configured SSH key is not readable." >&2
    return 1
  fi
  remote=(ssh -i "$SSH_KEY" -o IdentitiesOnly=yes -o BatchMode=yes "$SSH_USER@$SERVER_HOST")
}
