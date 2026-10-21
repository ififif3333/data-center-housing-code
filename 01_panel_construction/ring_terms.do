global CLOSE_RINGS "n_dc_ring_fine_0p0_0p5km n_dc_ring_fine_0p5_1p0km n_dc_ring_fine_1p0_1p5km n_dc_ring_fine_1p5_2p0km n_dc_ring_fine_2p0_2p5km n_dc_ring_fine_2p5_3p0km n_dc_ring_fine_3p0_3p5km n_dc_ring_fine_3p5_4p0km n_dc_ring_fine_4p0_4p5km n_dc_ring_fine_4p5_5p0km"
global OUTER_RINGS ""
forvalues k=5/19 {
    local next=`k'+1
    global OUTER_RINGS "$OUTER_RINGS n_dc_ring_`k'_`next'km"
}
global ALL_RINGS "$CLOSE_RINGS $OUTER_RINGS"
