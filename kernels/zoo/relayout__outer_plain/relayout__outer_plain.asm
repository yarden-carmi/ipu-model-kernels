    {# The neighbouring layouts require a lane transpose. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ;;
plane:
    SET LR3 LR1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
row:
    SET LR6 LR3 ; SUB LR7 LR0 CR1 ; SET LR8 CR0 ;;
tile:
    SET LR10 {{cr.tile_bound}} ; LD.MULT R0 LR6 {{cr.in0}} ;;
    INC LR8 1 ; BNE LR8 {{cr.oc}} count_ready ;;
    SET LR10 {{cr.last_bound}} ;;
count_ready:
    BEQ LR10 CR0 gathered ;;
    DEC LR10 1 ;;
gather:
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; ADD LR6 LR6 {{cr.ic}} ; LD.MULT R0 LR6 {{cr.in0}} ; INC LR7 1 ; BLT.S LR7 LR10 gather ;;
gathered:
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    BEQ LR8 {{cr.oc}} last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; ADD LR6 LR6 {{cr.ic}} ; SUB LR7 LR0 CR1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR4 1 ; INC.MODP2 LR5 CR1 7 ;;
    BNE LR5 CR0 same_chunk ;;
    INC LR3 1 ;;
same_chunk:
    BLT.S LR4 {{cr.height}} row ;;
    ADD LR1 LR1 {{cr.plane_rows}} ; INC LR9 1 ;;
    BLT.S LR9 {{cr.planes}} plane ;;
    HALT ;;
