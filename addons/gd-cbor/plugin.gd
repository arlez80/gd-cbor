#
# Concise Binary Object Representation for GDScript 4.x
#

@tool
extends EditorPlugin

# Nothing to do, the main logic to expose this to the user
# is done via `class_name` in `gdcbor.gd`.

func _get_plugin_name():
	return "GD-CBOR"
