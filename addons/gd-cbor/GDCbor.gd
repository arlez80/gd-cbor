#
# Concise Binary Object Representation for GDScript 4.x
#

extends Resource

class_name GDCbor

# ------------------------------------------------------------------------------

var stream:StreamPeerBuffer
var data:Variant = null

var error:Error = OK
var error_position:int = 0

# ------------------------------------------------------------------------------

const ERROR_NOT_IMPLEMENTED:int = -1
const ERROR_UNKNOWN_PRIMITIVE:int = -2
const ERROR_PARSE_BYTE_STRING_INDEFINE_LENGTH:int = -3
const ERROR_PARSE_TEXT_STRING_INDEFINE_LENGTH:int = -4
const ERROR_CONVERT_UNSUPPORTED_TYPE:int = -1000

# ------------------------------------------------------------------------------

enum MajorType {
	POSITIVE_INTEGER = 0,
	NEGATIVE_INTEGER = 1,
	BYTE_STRING = 2,
	TEXT_STRING = 3,
	ARRAY_OF_DATA_ITEMS = 4,
	MAP_OF_PAIRS_OF_DATA_ITEMS = 5,
	SEMANTIC_TAG = 6,
	PRIMITIVES = 7,
}

enum PrimitiveType {
	PRIMITIVE_FALSE = 20,
	PRIMITIVE_TRUE = 21,
	PRIMITIVE_NULL = 22,
	PRIMITIVE_UNDEFINED = 23,

	PRIMITIVE_HALF_FLOAT = 25,
	PRIMITIVE_SINGLE_FLOAT = 26,
	PRIMITIVE_DOUBLE_FLOAT = 27,

	PRIMITIVE_BREAK = 31,
}

# ------------------------------------------------------------------------------

class PrimitiveBreak:
	pass

class PrimitiveUndefined:
	pass

# ------------------------------------------------------------------------------

## 初期化
func _init( ) -> void:
	pass

## エラー発生
func raise_error( _error_code:Error ) -> void:
	self.error = _error_code
	self.error_position = self.stream.get_position( )

# ------------------------------------------------------------------------------

## 解析
## @param	_src
## @return	エラー内容
func parse( _src:PackedByteArray ) -> Error:
	self.stream = StreamPeerBuffer.new( )
	self.stream.big_endian = true
	self.stream.data_array = _src

	self.error = OK
	self.data = self._parse_item( )
	if self.error != OK:
		self.data = null

	return self.error

## 1ブロック解析
## @return	ブロックの内容
func _parse_item( ) -> Variant:
	var first: = self.stream.get_u8( )
	var major_type: = first >> 5
	var additional_information: = first & 0x1F

	match major_type:
		MajorType.POSITIVE_INTEGER:
			return self._parse_item_int( additional_information )
		MajorType.NEGATIVE_INTEGER:
			return ~self._parse_item_int( additional_information )
		MajorType.BYTE_STRING:
			return self._parse_item_byte_string( additional_information )
		MajorType.TEXT_STRING:
			return self._parse_item_text_string( additional_information )
		MajorType.ARRAY_OF_DATA_ITEMS:
			return self._parse_item_array( additional_information )
		MajorType.MAP_OF_PAIRS_OF_DATA_ITEMS:
			return self._parse_item_map( additional_information )
		MajorType.SEMANTIC_TAG:
			self.raise_error( self.ERROR_NOT_IMPLEMENTED )
		MajorType.PRIMITIVES:
			return self._parse_primitive( additional_information )

	return null

## 整数を解析
## @param	additional_information
## @return	数値
## @warning	極力インライン展開すること
func _parse_item_int( additional_information:int ) -> int:
	if additional_information <= 23:
		return additional_information
	elif additional_information == 24:
		return self.stream.get_u8( )
	elif additional_information == 25:
		return self.stream.get_u16( )
	elif additional_information == 26:
		return self.stream.get_u32( )
	elif additional_information == 27:
		return self.stream.get_u64( )

	return 0

## バイナリデータを解析
## @param	additional_information
## @return	バイナリデータ
func _parse_item_byte_string( additional_information:int ) -> PackedByteArray:
	if additional_information == 31:
		# 長さ未定義
		var buffer: = PackedByteArray( )
		while true:
			var first: = self.stream.get_u8( )
			if first == 0xff:
				break
			if ( first >> 5 ) == MajorType.BYTE_STRING:
				var length: = self._parse_item_int( first )
				buffer.append_array( PackedByteArray( self.stream.get_data( length ) ) )
			else:
				self.raise_error( ERROR_PARSE_BYTE_STRING_INDEFINE_LENGTH )
				break
		return buffer
	else:
		var length: = self._parse_item_int( additional_information )
		return PackedByteArray( self.stream.get_data( length ) )

## テキストデータを解析
## @param	additional_information
## @return	テキストデータ
func _parse_item_text_string( additional_information:int ) -> String:
	if additional_information == 31:
		# 長さ未定義
		var buffer: = ""
		while true:
			var first: = self.stream.get_u8( )
			if first == 0xff:
				break
			if ( first >> 5 ) == MajorType.BYTE_STRING:
				var length: = self._parse_item_int( first )
				buffer += self.stream.get_partial_data( length )[1].get_string_from_ascii( )
			else:
				self.raise_error( ERROR_PARSE_TEXT_STRING_INDEFINE_LENGTH )
				break
		return buffer
	else:
		var length: = self._parse_item_int( additional_information )
		return self.stream.get_partial_data( length )[1].get_string_from_ascii( )

## 配列データを解析
## @param	additional_information
## @return	配列
func _parse_item_array( additional_information:int ) -> Array:
	var array:Array = []

	if additional_information == 31:
		# 長さ未定義
		while true:
			var item: = self._parse_item( )
			if item is PrimitiveBreak or self.error != OK:
				break
			array.append( item )
	else:
		for i in self._parse_item_int( additional_information ):
			array.append( self._parse_item( ) )
			if self.error != OK: break

	return array

## 辞書データを解析
## @param	additional_information
## @return	辞書
func _parse_item_map( additional_information:int ) -> Dictionary:
	var items:Dictionary = {}

	if additional_information == 31:
		# 長さ未定義
		while true:
			var k: = self._parse_item( )
			if k is PrimitiveBreak or self.error != OK:
				break
			var v: = self._parse_item( )
			if self.error != OK:
				break
			items[k] = v
	else:
		var length: = self._parse_item_int( additional_information )
		for i in length:
			var k = self._parse_item( )
			if self.error != OK: break
			var v = self._parse_item( )
			if self.error != OK: break
			items[k] = v
	return items

## プリミティブデータを解析
## @param	additional_information
## @return	値
func _parse_primitive( additional_information:int ) -> Variant:
	match additional_information:
		PrimitiveType.PRIMITIVE_FALSE:
			return false
		PrimitiveType.PRIMITIVE_TRUE:
			return true
		PrimitiveType.PRIMITIVE_NULL:
			return null
		PrimitiveType.PRIMITIVE_UNDEFINED:
			return PrimitiveUndefined.new( )

		PrimitiveType.PRIMITIVE_HALF_FLOAT:
			return self.stream.get_half( )
		PrimitiveType.PRIMITIVE_SINGLE_FLOAT:
			return self.stream.get_single( )
		PrimitiveType.PRIMITIVE_DOUBLE_FLOAT:
			return self.stream.get_double( )

		PrimitiveType.PRIMITIVE_BREAK:
			return PrimitiveBreak.new( )

		_:
			self.raise_error( ERROR_UNKNOWN_PRIMITIVE )

	return null

# ------------------------------------------------------------------------------

func binarify( src:Variant ) -> PackedByteArray:
	self.stream = StreamPeerBuffer.new( )
	self.stream.big_endian = true
	self._binarify_item( src )
	return self.stream.data_array

func _binarify_item( src:Variant ) -> void:
	match typeof( src ):
		TYPE_NIL:
			self.stream.put_u8( ( int( MajorType.PRIMITIVES ) << 5 ) | int( PrimitiveType.PRIMITIVE_NULL ) )
		TYPE_BOOL:
			if src:
				self.stream.put_u8( ( int( MajorType.PRIMITIVES ) << 5 ) | int( PrimitiveType.PRIMITIVE_TRUE ) )
			else:
				self.stream.put_u8( ( int( MajorType.PRIMITIVES ) << 5 ) | int( PrimitiveType.PRIMITIVE_FALSE ) )
		TYPE_INT:
			var number: = src as int
			if 0 <= number:
				self._binarify_item_int( MajorType.POSITIVE_INTEGER, number )
			else:
				self._binarify_item_int( MajorType.NEGATIVE_INTEGER, ~number )
		TYPE_FLOAT:
			self.stream.put_u8( ( int( MajorType.PRIMITIVES ) << 5 ) | int( PrimitiveType.PRIMITIVE_DOUBLE_FLOAT ) )
			# TODO: 特定の値を HALF にしてしまう？ -1.0、0.0、1.0の3つはそれでもいいかも
			self.stream.put_double( src as float )
		TYPE_STRING:
			var s: = src as String
			self._binarify_item_int( MajorType.TEXT_STRING, s.length( ) )
			self.stream.put_data( s.to_ascii_buffer( ) )
		TYPE_DICTIONARY:
			var d: = src as Dictionary
			self._binarify_item_int( MajorType.MAP_OF_PAIRS_OF_DATA_ITEMS, d.size( ) )
			for k in d.keys( ):
				self._binarify_item( k )
				self._binarify_item( d[k] )
		TYPE_ARRAY:
			var a: = src as Array
			self._binarify_item_int( MajorType.ARRAY_OF_DATA_ITEMS, a.size( ) )
			for v in a:
				self._binarify_item( v )
		TYPE_PACKED_BYTE_ARRAY:
			var pba: = src as PackedByteArray
			self._binarify_item_int( MajorType.BYTE_STRING, pba.size( ) )
			self.stream.put_data( pba )
		TYPE_PACKED_INT32_ARRAY:
			var pba: = ( src as PackedInt32Array ).to_byte_array( )
			self._binarify_item_int( MajorType.BYTE_STRING, pba.size( ) )
			self.stream.put_data( pba )
		TYPE_PACKED_INT64_ARRAY:
			var pba: = ( src as PackedInt64Array ).to_byte_array( )
			self._binarify_item_int( MajorType.BYTE_STRING, pba.size( ) )
			self.stream.put_data( pba )
		TYPE_PACKED_FLOAT32_ARRAY:
			var pba: = ( src as PackedFloat32Array ).to_byte_array( )
			self._binarify_item_int( MajorType.BYTE_STRING, pba.size( ) )
			self.stream.put_data( pba )
		TYPE_PACKED_FLOAT64_ARRAY:
			var pba: = ( src as PackedFloat64Array ).to_byte_array( )
			self._binarify_item_int( MajorType.BYTE_STRING, pba.size( ) )
			self.stream.put_data( pba )
		TYPE_PACKED_STRING_ARRAY:
			var psa: = src as PackedStringArray
			self._binarify_item_int( MajorType.ARRAY_OF_DATA_ITEMS, psa.size( ) )
			for s in psa:
				self._binarify_item_int( MajorType.TEXT_STRING, s.length( ) )
				self.stream.put_data( s.to_ascii_buffer( ) )

		_:
			self.error = self.ERROR_CONVERT_UNSUPPORTED_TYPE

func _binarify_item_int( major_type:MajorType, number:int ) -> void:
	if number <= 23:
		self.stream.put_u8( ( int( major_type ) << 5 ) | number )
	elif number <= 255:
		self.stream.put_u8( ( int( major_type ) << 5 ) | 24 )
		self.stream.put_u8( number )
	elif number <= 65535:
		self.stream.put_u8( ( int( major_type ) << 5 ) | 25 )
		self.stream.put_u16( number )
	elif number <= 0xFFFFFFFF:
		self.stream.put_u8( ( int( major_type ) << 5 ) | 26 )
		self.stream.put_u32( number )
	else:
		self.stream.put_u8( ( int( major_type ) << 5 ) | 27 )
		self.stream.put_u64( number )
