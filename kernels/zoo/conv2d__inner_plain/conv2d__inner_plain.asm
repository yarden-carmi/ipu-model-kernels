{% set positions = [0,1,2,3,13,14,15,16,29,30,31,32,45,46] %}
{% macro row(half) %}
    LD.MULT R0 LR8 {{cr.in0}} ; SET LR13 LR8 ; SET LR11 LR4 ;;
    INC LR13 1 ; DEC LR11 1 ; SET LR12 CR0 ;;
    LD.MULT R1 LR13 {{cr.in0}} ;;
    {% if half %}INC LR12 64 ;;{% endif %}
    DEC LR12 1 ;;
    {% for k in range(14) %}
    MULT.RC.VE LR12 LR11 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.tail}}.H ; INC LR11 1 ; INC LR12 {{positions[k] - (positions[k-1] if k else -1)}} ;;
    {% endfor %}
    INC LR8 2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
channel:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
    INC LR5 1 ; INC LR6 1 ;;
block:
    LD.MULT R0 LR2 {{cr.initial}} ;;
    MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_initial}}.L ; ACC.ADD.FIRST ;;
pixel:
    SET LR7 LR1 ; SET LR8 LR3 ; SET LR9 CR0 ;;
    INC LR7 1 ;;
input_channel:
    SET LR10 CR0 ;;
    INC LR10 {{kh}} ;;
ky:
    LD.MULT.CYCLIC LR7 {{cr.weights}} LR15 ;;
    {{ row(false) }}
    {{ row(true) }}
    INC LR7 1 ; DEC LR10 2 ;;
    BLT.S CR0 LR10 ky ;;
    ADD LR8 LR8 {{cr.width}}.H ; INC LR9 1 ;;
    BLT.S LR9 {{cr.dims}}.H input_channel ;;
    INC LR6 1 ; INC LR5 1 ; INC LR4 {{stride}} ;;
    BLT.S LR4 {{cr.width}}.L x_ready ;;
    SET LR4 CR0 ; INC LR3 {{stride * 2}} ;;
x_ready:
    BGE.S LR5 {{cr.limits}}.L last_block ;;
    BLT.S LR6 LR14 pixel ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ; SET LR6 CR0 ; B block ;;
last_block:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ; INC LR1 {{1 + cin * (kh // 2)}} ; INC LR0 1 ;;
    BLT.S LR0 {{cr.limits}}.H channel ;;
    HALT ;;
