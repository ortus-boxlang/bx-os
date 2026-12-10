<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>aether</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_mark_hi }}"/><stop offset=".55" stop-color="{{ icon_mark }}"/><stop offset="1" stop-color="{{ icon_red_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    
    <clipPath id="wallpaper">
      <rect x="100" y="116" width="312" height="164" rx="14"/>
    </clipPath>
  </defs>
<g filter="url(#bxos-sh)">
  <!-- No window around it: Aether is an app of its own, not a terminal one. -->
  <g transform="translate(256 256) scale(1.3) translate(-256 -252)">
    <!-- The wallpaper the colors come from; one hard shadow, as Hype's slides. -->
    <rect x="100" y="116" width="312" height="164" rx="14" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="100" y="116" width="312" height="164" rx="14" fill="url(#main)"/>
    <g clip-path="url(#wallpaper)">
      <circle cx="330" cy="176" r="26" fill="url(#bxp)"/>
      <path d="M100 280V232C152 200 200 204 250 232C300 260 356 256 412 220V280Z" fill="{{ icon_shadow_soft }}" opacity=".35"/>
    </g>
    <!-- The palette. -->
    <circle cx="138" cy="348" r="34" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <circle cx="217" cy="348" r="34" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <circle cx="296" cy="348" r="34" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <circle cx="138" cy="348" r="34" fill="url(#bxp)"/>
    <circle cx="217" cy="348" r="34" fill="{{ icon_red }}"/>
    <circle cx="296" cy="348" r="34" fill="{{ icon_orange }}"/>
    <!-- The swatch picked as the accent, raised off the window. -->
    <circle cx="375" cy="344" r="38" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <circle cx="375" cy="344" r="38" fill="{{ icon_yellow }}"/>
    <circle cx="375" cy="344" r="12" fill="{{ icon_shadow_soft }}" opacity=".35"/>
  </g>
</g>
</svg>
