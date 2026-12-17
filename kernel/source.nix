{ fetchzip }:
let
  rev = "c441c840908e1e70fffc116c956a080b02ea6c93";
in
fetchzip {
  name = "linux-vayu-source";
  url = "https://gitlab.nura.eco/Lunitur/linux-vayu/-/archive/${rev}/linux-vayu-${rev}.tar.gz";
  hash = "sha256-6r/DTaBVmx0Fn5uXSUYu+kmYtZAzZToGux3zv4ShAAs=";
}
