# Donation footer review — September 23, 2026

Four-player final scorecards for Stroke Play, Skins, and Pin Challenge were rendered with Godot 4.7.2 / Apple M1 and visually inspected. The quiet footer stays below the main actions without covering scores; Donate uses a normal text label and no automatic focus. A missing external-link glyph found in the browser was removed before the final build. Hover and keyboard focus use matching, readable colors.

Validation: 44 Godot donation checks passed; the full browser journey passed 77 checks with no browser errors, including actual two-player three-hole Pin Challenge play, opening the Stripe sandbox, closing checkout, preserved scores, and returning to the clubhouse. The final label/style-only correction was rebuilt and rendered in all three native scorecards. Stripe-hosted checkout separately passed decline/retry and a successful custom $3 sandbox contribution, verified as paid using the Stripe API. No real charge or production deployment was made.

Reproduce these images with `godot --path . --script res://tests/donation_tests.gd -- --visual`. The harness injects hole outcomes for layout coverage, and writes `/tmp/breakfast-donation-mode-{0,1,2}.png`; the browser journey uses real swing inputs.

## Live release

`live-web-results.png` captures the published site with the live checkout footer. The complete public-game journey passed 77 checks with no browser errors. Production webhook testing used the real sandbox payment event, verified durable storage and duplicate handling, and did not submit a real payment. See DONATIONS.md for operations.

## Home-screen addition — September 25, 2026

`home-donate.png` shows the quiet Donate link below Short-game practice. It uses the existing live checkout, keeps the user's clubhouse setup when checkout closes, and hides behind help/settings/Parsec overlays and during name entry. Final-result donation placement remains unchanged. The native state checks passed 54 checks.

The updated full browser journey passed 80 checks with zero browser errors, including both home and final-results Stripe redirects. No payment was submitted.
