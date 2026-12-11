{% macro mac() %}
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR3 1 ; BNE LR3 LR7 lane ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 {{cr.rows}} ; SET LR14 CR0 ;;
    DEC LR5 1 ;;
    SET LR15 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ; SET LR11 LR14 ;;
    SET LR12 LR15 ; DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; SET LR2 LR8 ;;
    SET LR1 {{cr.chunks}} ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 LR9 ; SET LR7 LR9 ;;
    DEC LR3 1 ; INC LR7 126 ;;
lane:
    {{mac()}}
    ADD LR2 LR2 {{cr.plane}} ; DEC LR1 1 ; BNE LR1 CR1 chunk ;;
    SET LR13 CR0 ; SET LR7 {{cr.width128}} ;;
    DEC LR13 1 ; DEC LR7 1 ;;
gather:
    LD.MULT R0 LR11 {{cr.in1}} ;;
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; AGG.SUM LR13 {{cr.scalar}}.L ; INC LR11 {{s0_m // 128}} ; INC LR13 1 ;;
    INC LR12 {{s0_m % 128}} ;;
    BLT.S LR12 {{cr.width128}} no_carry ;;
    DEC LR12 128 ; INC LR11 1 ;;
no_carry:
    BNE LR13 LR7 gather ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
    INC LR15 1 ;;
    BLT.S LR15 {{cr.width128}} no_origin_carry ;;
    SET LR15 CR0 ; INC LR14 1 ;;
no_origin_carry:
    INC LR8 {{s0_k // 128}} ;;
    DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
