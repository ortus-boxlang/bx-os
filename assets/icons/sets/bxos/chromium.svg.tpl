<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>chromium</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_blue_hi }}"/><stop offset=".55" stop-color="{{ icon_blue }}"/><stop offset="1" stop-color="{{ icon_orange_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The logo's own drawing, on its 24 unit square, as Chrome's. Each
         segment runs out from a line tangent to the ring, with no gap. -->
    <g transform="translate(88 88) scale(14)">
      <!-- Its silhouette, as one hard shadow, as Hype's slides. -->
      <circle cx="12" cy="12.6" r="12" fill="{{ icon_shadow_soft }}"/>
      <!-- The top segment, darkest. -->
      <path d="M12 6.545H22.69A12 12 0 0 0 1.931 5.47L7.276 14.727Z" fill="url(#main)"/>
      <path d="M12 6.545H22.69A12 12 0 0 0 1.931 5.47L7.276 14.727Z" fill="{{ icon_shadow_soft }}" fill-opacity=".3"/>
      <!-- The left segment, between the two. -->
      <path d="M7.276 14.727L1.931 5.47A12 12 0 0 0 11.379 23.985L16.724 14.727Z" fill="url(#main)"/>
      <!-- The right segment, lightest. -->
      <path d="M16.724 14.727L11.379 23.985A12 12 0 0 0 22.69 6.545H12Z" fill="url(#bxp)"/>
      <path d="M16.724 14.727L11.379 23.985A12 12 0 0 0 22.69 6.545H12Z" fill="url(#main)" fill-opacity=".55"/>
      <!-- The ring, pale, around its center. -->
      <circle cx="12" cy="12" r="5.455" fill="url(#bxp)"/>
      <circle cx="12" cy="12" r="4.364" fill="url(#main)"/>
    </g>
  </g>
</g>
</svg>
