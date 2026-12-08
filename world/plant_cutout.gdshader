shader_type spatial;
render_mode diffuse_burley, specular_disabled, world_vertex_coords, cull_disabled;
// Cohesion pass: drawn leaf sprays, cut out along their outline (see world/plant.gdshaderinc).
#define TWO_SIDED
#define CUTOUT
#include "res://world/plant.gdshaderinc"
