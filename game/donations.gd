extends RefCounted

# Public Stripe Payment Link only. Never put API keys in a game export.
# Live Payment Link belongs to the Breakfast Balls account; see DONATIONS.md.
const CHECKOUT_URL: String="https://donate.stripe.com/3cI00i4Tp9umac5fI32VG00"
const IS_SANDBOX: bool=false

static func eligible(game: Node) -> bool:
	return game.state in ["menu","finished"] and not game.practice_active and not game.help_open and not game.settings_open and not game.parsec_setup_open

static func valid_url(url: String) -> bool:
	return (url.begins_with("https://donate.stripe.com/") or url.begins_with("https://buy.stripe.com/")) and not url.contains("\n")

static func open_checkout(game: Node) -> String:
	if not eligible(game): return ""
	if not valid_url(CHECKOUT_URL): return "Donations unavailable. Thanks for playing!"
	if OS.has_feature("web"):
		# Open from the button gesture. Preserve the game and its final scorecard.
		var opened=JavaScriptBridge.eval("""(() => {
			const checkout = window.open(%s, '_blank');
			if (!checkout) return false;
			checkout.opener = null;
			return true;
		})();"""%JSON.stringify(CHECKOUT_URL),true)
		if not opened: return "Allow pop-ups, then try Donate again."
	elif OS.shell_open(CHECKOUT_URL)!=OK:
		return "Couldn't open checkout. Please try again."
	return "Checkout opened in your browser." if game.state=="menu" else "Checkout opened. Your round results will stay here."
