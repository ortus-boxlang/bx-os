<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>windows</title>
  <defs><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6" stdDeviation="8" flood-color="#000" flood-opacity=".38"/></filter>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_cyan }}"/>
      <stop offset="1" stop-color="{{ icon_cyan_hi }}"/>
    </linearGradient>
    <path id="logo" d="M0,0H11.377V11.372H0ZM12.623,0H24V11.372H12.623ZM0,12.623H11.377V24H0Zm12.623,0H24V24H12.623"/>
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <g transform="translate(98 98) scale(13.1667)">
      <use href="#logo" fill="{{ icon_shadow_soft }}" transform="translate(0 0.6076)"/>
      <use href="#logo" fill="url(#main)"/>
    </g>
  </g>
</g>
</svg>
