# Court uniform visual variant

`HumanCourtUniform.glb` is a material variant of the pinned Quaternius CC0 model, using the existing basketball and locomotion animation set. See [the original license](License.txt).

Run `node tool/style-court-uniform.cjs` from the Flutter project to regenerate it. The generator checks the input SHA-256 and groups existing triangles into jersey, trim, shorts, skin, socks and shoes. It keeps vertex attributes, skin weights, joint nodes, inverse bind matrices and animation samples unchanged. The network server continues to sample the original pinned asset. The local match renderer uses the uniform variant with the same rig.
