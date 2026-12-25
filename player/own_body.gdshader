shader_type spatial;
render_mode diffuse_burley, skip_vertex_transform, cull_disabled;
// Your own body as you see it when you look down: no head, no arms, and dark inside the collar.
#define OWN_BODY
#include "res://player/survivor.gdshaderinc"
