# GD-CBOR

It is encode/decode implementation of [Concise Binary Object Representation](https://cbor.io/).

[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/E1E44AWTA)

## How to Use

### Parse

You can use this like a JSON.parse in GDScript.

```
func _ready( ):
	var cbor: = CBor.new( )
	if cbor.parse( FileAccess.get_file_as_bytes( "path/to/data.cbor" ) ) != OK:
		print( cbor.error )

	print( cbor.data )
```

### Binarify

You can use this like a JSON.stringify in GDScript.

```
func _ready( ):
	var cbor: = CBor.new( )
	print( cbor.binarify( [1, -2, 3, 3.1415926535, "aaa", {"test": "value"}, null, true, false] ) )
```

## License

MIT License

## Author

あるる / きのもと 結衣 @arlez80
