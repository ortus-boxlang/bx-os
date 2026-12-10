<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>application-x-executable</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_cyan_hi }}"/><stop offset=".55" stop-color="{{ icon_cyan }}"/><stop offset="1" stop-color="{{ icon_cyan_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The window; one hard shadow, as Terminal and Agent. -->
    <rect x="76" y="92" width="360" height="328" rx="22" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="76" y="92" width="360" height="328" rx="22" fill="url(#bxd)" stroke="{{ icon_edge }}" stroke-width="3"/>
    <!-- Titlebar band. -->
    <path d="M77.5 114Q77.5 93.5 98 93.5H414Q434.5 93.5 434.5 114V162H77.5Z" fill="{{ icon_shadow_soft }}" transform="translate(0 6)"/>
    <path d="M77.5 114Q77.5 93.5 98 93.5H414Q434.5 93.5 434.5 114V162H77.5Z" fill="url(#main)"/>
    <!-- Window buttons on the right, as Omarchy's titlebars. -->
    <circle cx="362" cy="128" r="11" fill="url(#bxd)" opacity=".75"/>
    <circle cx="398" cy="128" r="11" fill="{{ icon_mark }}"/>
    <!-- Centered app mark inside the window. -->
    <rect x="196" y="226" width="120" height="120" rx="22" fill="{{ icon_shadow_soft }}" transform="translate(0 6)"/>
    <rect x="196" y="226" width="120" height="120" rx="22" fill="none" stroke="{{ icon_edge }}" stroke-width="18"/>
    <rect x="234" y="264" width="44" height="44" rx="10" fill="{{ icon_mark }}"/>
  </g>
</g>
</svg>
