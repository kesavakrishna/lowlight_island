shader_type spatial;
render_mode diffuse_burley, world_vertex_coords, cull_disabled;
// Cohesion pass: two-sided model surfaces: leaves, petals, fronds (see world/plant.gdshaderinc).
#define TWO_SIDED
#include "res://world/plant.gdshaderinc"
