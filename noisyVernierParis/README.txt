noisyVernier.m:

Present a peripheral vernier, either alone, inside one square, or inside
the central square of an array of squares.

The vernier and squares form the signal, which is added to the noise.
Noise is generated on a grid of square cells, each measuring
Grid.elemPx × Grid.elemPx screen pixels and containing one noise value.

Spatial parameters ending in _e are expressed in grid cells and converted
to pixels before drawing. Smaller cells produce finer noise; larger cells
produce coarser noise. Changing Grid.elemPx also scales stimulus dimensions
when their values in grid cells remain unchanged.
In a fraction of trials VernierAbsentFraction, the vernier is absent.
Text is available both in English and French.

noisyVernier_matrix_run.m:

Run n blocks of a chosen condition at a pre-defined eccentricity  

noisyVernier_calib_run.m:

Run one block of a chosen condition at a chosen eccentricity 

noisyVernier_check_run.m:

Run a blocks of all conditions at each calibrated signal strength (3x3)