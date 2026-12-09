{% set pack = [1, 128 // in0_d3 // 2] | max %}
{% set group = pack * in0_d3 %}
{% set pitch = ((in0_d2 + pack - 1) // pack) * ((group + 127) // 128) %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ; INC LR8 {{ group }} ;;
batch:
    SET LR15 CR0 ; SET LR5 LR14 ;;
row:
    SET LR9 LR5 ; SET LR10 CR0 ;;
divloop:
    BLT.S LR9 LR8 divided ;;
    SUB LR9 LR9 LR8 ; INC LR10 {{ (group + 127) // 128 }} ; B divloop ;;
divided:
    SET LR2 CR0 ; SET LR12 {{ cr.outwidth }} ; SET LR11 LR13 ;;
    DEC LR11 1 ;;
    LD.MULT R1 LR3 {{ cr.in1 }} ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
gather:
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR10 {{ pitch }} ; DEC LR12 1 ; INC LR11 1 ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    BEQ LR12 CR0 endrow ;;
    INC LR2 1 ;;
    BLT.S LR2 LR13 gather ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR3 1 ;;
    INC LR1 1 ; SET LR2 CR0 ; SET LR11 LR13 ; LD.MULT R1 LR3 {{ cr.in1 }} ;;
    DEC LR11 1 ; B gather ;;
endrow:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR3 1 ;;
    INC LR1 1 ; INC LR15 1 ; INC LR5 {{ out0_d0 }} ;;
    BLT.S LR15 {{ cr.dims }}.H row ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.dims }}.L batch ;;
    HALT ;;
