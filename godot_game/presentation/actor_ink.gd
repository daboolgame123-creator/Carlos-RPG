extends RefCounted
## Submit the ordered body quads as one canvas draw. The weapon, hit
## effects and feet remain in their existing canvas and depth layers.
var points := PackedVector2Array()
var colors := PackedColorArray()

func rect(x: float, y: float, width: float, height: float, color: Color) -> void:
	quad(Vector2(x,y),Vector2(x+width,y),Vector2(x+width,y+height),Vector2(x,y+height),color)

func line(start: Vector2, end: Vector2, color: Color, width: float) -> void:
	var edge := (end-start).orthogonal().normalized()*(width*0.5)
	quad(start-edge,start+edge,end+edge,end-edge,color)

func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
	points.append_array(PackedVector2Array([a,b,c,a,c,d]))
	for i in 6: colors.append(color)

func paint(canvas: Node2D) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	canvas.draw_mesh(mesh,null)
	return mesh
