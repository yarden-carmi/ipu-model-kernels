    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ;;
outer:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
width:
    SET LR8 LR6 ; SET LR9 CR0 ;;
{% for i in range(13) %}
    ADD LR8 LR8 LR8 ;;
{% endfor %}
divide:
    BLT.S LR8 {{cr.denom}} weights ;;
    SUB LR8 LR8 {{cr.denom}} ; INC LR9 1 ; B divide ;;
weights:
    SET LR10 CR0 ; SET LR11 LR7 ;;
    ADD LR11 LR11 LR1 ;;
column:
    LD.MULT R0 LR11 {{cr.in0}} ;;
    MULT.VE LR0 CR0 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    SET LR12 LR9 ; SET LR13 {{cr.sixteen}} ;;
    ADD LR13 LR13 LR13 ;;
    ADD LR13 LR13 LR13 ;;
    ADD LR13 LR13 LR13 ;;
    SUB LR13 LR13 LR9 ;;
    BEQ LR13 CR0 right ;;
left_loop:
    BLT.S LR13 {{cr.sixteen}} left_small ;;
    MULT.VE LR0 {{cr.eighth}} 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD ; SUB LR13 LR13 {{cr.sixteen}} ; B left_loop ;;
left_small:
    BEQ LR13 CR0 right ;;
    SET LR14 CR0 ;;
    INC LR14 64 ;;
    BLT.S LR13 LR14 left_tiny ;;
    MULT.VE LR0 {{cr.medium}} 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD ; DEC LR13 64 ; B left_small ;;
left_tiny:
    MULT.VE LR0 {{cr.unit}} 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD ; DEC LR13 1 ;;
    BNE LR13 CR0 left_loop ;;
right:
    BEQ LR12 CR0 store ;;
    ADD LR14 LR11 {{cr.pitch}} ;;
    LD.MULT R0 LR14 {{cr.in0}} ;;
right_loop:
    BLT.S LR12 {{cr.sixteen}} right_small ;;
    MULT.VE LR0 {{cr.eighth}} 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD ; SUB LR12 LR12 {{cr.sixteen}} ; B right_loop ;;
right_small:
    BEQ LR12 CR0 store ;;
    SET LR14 CR0 ;;
    INC LR14 64 ;;
    BLT.S LR12 LR14 right_tiny ;;
    MULT.VE LR0 {{cr.medium}} 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD ; DEC LR12 64 ; B right_small ;;
right_tiny:
    MULT.VE LR0 {{cr.unit}} 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD ; DEC LR12 1 ;;
    BNE LR12 CR0 right_loop ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ; INC LR11 1 ; INC LR10 1 ;;
    BLT.S LR10 {{cr.rows}} column ;;
    ADD LR6 LR6 {{cr.step}} ; INC LR5 1 ;;
advance:
    BLT.S LR6 {{cr.denom}} next ;;
    SUB LR6 LR6 {{cr.denom}} ; ADD LR7 LR7 {{cr.pitch}} ; B advance ;;
next:
    BLT.S LR5 LR15 width ;;
    ADD LR1 LR1 {{cr.plane}} ; INC LR4 1 ;;
    BLT.S LR4 LR3 outer ;;
    HALT ;;
