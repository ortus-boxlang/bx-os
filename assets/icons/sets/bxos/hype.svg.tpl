<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512"><g transform="translate(256.0 256.0) scale(0.866) translate(-256.0 -257.0)">
  <title>hype</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_blue_hi }}"/><stop offset=".55" stop-color="{{ icon_blue }}"/><stop offset="1" stop-color="{{ icon_red_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    <linearGradient id="ink" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_blue_hi }}"/>
      <stop offset="1" stop-color="{{ icon_orange }}"/>
    </linearGradient>
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.36) translate(-256 -259)">
    <!-- Each slide behind is narrower and peeks out above; one hard shadow per slide. -->
    <rect x="132" y="133" width="248" height="140" rx="16" fill="{{ icon_orange }}"/>
    <rect x="108" y="159" width="296" height="167" rx="17" fill="{{ icon_shadow_soft }}"/>
    <rect x="108" y="159" width="296" height="161" rx="17" fill="url(#main)"/>
    <rect x="84" y="185" width="344" height="200" rx="18" fill="{{ icon_shadow_soft }}"/>
    <rect x="84" y="185" width="344" height="194" rx="18" fill="url(#bxd)" stroke="{{ icon_edge }}" stroke-width="3"/>
    <path d="M153.800 218.400L145 293.200M184.600 218.400L175.800 293.200M131.800 242.600H202.200M127.400 269H197.800" fill="none" stroke="url(#ink)" stroke-width="17" stroke-linecap="round"/>
    <rect x="228" y="243" width="164" height="25" rx="12.500" fill="url(#bxp)"/>
    <rect x="122" y="320" width="270" height="15" rx="7.500" fill="{{ icon_ink }}"/>
    <rect x="122" y="347" width="186" height="15" rx="7.500" fill="{{ icon_ink }}" opacity=".55"/>
  </g>
</g>
</g></svg>
