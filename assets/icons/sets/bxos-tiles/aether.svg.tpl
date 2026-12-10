<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 512 512" width="512" height="512" role="img" aria-label="aether">
<!-- BxOS Tiles icon set. Copyright Ortus Solutions and Luis Majano. Apache License 2.0. -->
<title>aether</title>
<defs>
<linearGradient id="bxt-f" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}" stop-opacity=".86"/><stop offset="1" stop-color="{{ icon_body }}" stop-opacity=".94"/></linearGradient>
<linearGradient id="bxt-g" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff" stop-opacity=".34"/><stop offset=".5" stop-color="#fff" stop-opacity=".06"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>
<filter id="bxt-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="10" stdDeviation="12" flood-color="{{ icon_shadow }}" flood-opacity=".42"/></filter>
</defs>
<g filter="url(#bxt-sh)"><rect x="24" y="24" width="464" height="464" rx="104" fill="url(#bxt-f)"/></g>
<rect x="24" y="24" width="464" height="232" rx="104" fill="url(#bxt-g)"/>
<rect x="25" y="25" width="462" height="462" rx="103" fill="none" stroke="#fff" stroke-opacity=".28" stroke-width="2"/>
<svg x="105" y="105" width="302" height="302" viewBox="0 0 512 512">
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
</svg>
