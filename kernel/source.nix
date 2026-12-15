{ fetchzip }:
let
  rev = "059cb28a9428f1c9c668649d5b382ad205064b5b";
in
fetchzip {
  name = "linux-vayu-source";
  url = "https://gitlab.nura.eco/Lunitur/linux-vayu/-/archive/${rev}/linux-vayu-${rev}.tar.gz";
  hash = "sha256-CcgD5aRvYmIpNC+xLDjeUYm1Gux1/q4FU2wegjt4p/c=";
}
