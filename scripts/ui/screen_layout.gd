class_name ScreenLayout
extends RefCounted


static func safe_rect(viewport: Viewport) -> Rect2:
	var bounds: Rect2 = viewport.get_visible_rect()
	if not OS.has_feature("android"):
		return bounds
	return map_safe_rect(bounds, viewport.get_screen_transform(), Rect2(DisplayServer.get_display_safe_area()))


static func map_safe_rect(bounds: Rect2, viewport_to_screen: Transform2D, display_safe: Rect2) -> Rect2:
	if not display_safe.has_area() or is_zero_approx(viewport_to_screen.determinant()):
		return bounds
	var clipped: Rect2 = bounds.intersection(viewport_to_screen.affine_inverse() * display_safe)
	return clipped if clipped.has_area() else bounds
