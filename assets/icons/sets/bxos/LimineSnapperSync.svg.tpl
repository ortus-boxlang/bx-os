<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>LimineSnapperSync</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_cyan_hi }}"/><stop offset=".55" stop-color="{{ icon_cyan }}"/><stop offset="1" stop-color="{{ icon_red_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The plate; one hard shadow, as Hype's slides. -->
    <rect x="84" y="84" width="344" height="344" rx="54" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="84" y="84" width="344" height="344" rx="54" fill="url(#bxd)" stroke="{{ icon_edge }}" stroke-width="3"/>
    <!-- Restore arc and arrowhead. -->
    <g fill="none" stroke="{{ icon_shadow_soft }}" stroke-width="34" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 8)">
      <path d="M164 218A102 102 0 1 1 174 316"/>
      <path d="M148 156V224H216"/>
    </g>
    <g fill="none" stroke="url(#main)" stroke-width="34" stroke-linecap="round" stroke-linejoin="round">
      <path d="M164 218A102 102 0 1 1 174 316"/>
      <path d="M148 156V224H216"/>
    </g>
    <!-- Clock hands in highlight. -->
    <path d="M256 204V260L298 286" fill="none" stroke="{{ icon_shadow_soft }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 6)"/>
    <path d="M256 204V260L298 286" fill="none" stroke="{{ icon_orange }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round"/>
  </g>
</g>
</svg>
