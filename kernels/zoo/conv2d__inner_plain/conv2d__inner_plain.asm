{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro tap(y, x) %}
{% set dy = y - padding %}
{% set dx = x - padding %}
    SET LR8 LR5 ; SET LR9 LR6 ;;
{% if dy < 0 %}    DEC LR8 {{ -dy }} ; DEC LR9 {{ -dy }} ;;
{% elif dy > 0 %}    INC LR8 {{ dy }} ; INC LR9 {{ dy }} ;;
{% endif %}
    BLT.S LR9 CR0 skip_{{ y }}_{{ x }} ;;
    BGE.S LR9 {{ cr.sizes }}.L skip_{{ y }}_{{ x }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp if stride == 2 else cr.in0 }} LR10 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp if stride == 2 else cr.in0 }} LR11 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp if stride == 2 else cr.in0 }} LR12 ;;
    LD.MULT R0 LR3 {{ cr.weights }} ;;
    LD.MULT R1 LR3 {{ cr.weights }} ; INC LR3 1 ;;
    MULT.RC.VV {{ ['LR13','LR10','LR14'][dx+1] }} R0 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.ADD ; INC LR3 1 ;;
    MULT.RC.VV {{ ['LR13','LR10','LR14'][dx+1] }} R1 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.ADD ; B end_{{ y }}_{{ x }} ;;
skip_{{ y }}_{{ x }}:
    INC LR3 2 ;;
end_{{ y }}_{{ x }}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 128 ; SET LR12 CR0 ;;
    INC LR12 255 ; INC LR12 1 ; SET LR13 LR10 ;;
    SET LR14 LR10 ;;
    DEC LR13 1 ; INC LR14 1 ;;
{% if stride == 2 %}
    SET LR7 CR0 ;;
prepare_stride:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.STRIDE 16 on off LR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ qi }} {{ cr.tmp }} LR7 ;;
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.inputrows }} prepare_stride ;;
{% endif %}
channel:
    SET LR4 CR0 ; SET LR6 CR0 ;;
row:
    SET LR3 LR2 ; SET LR5 LR6 ;;
    LD.MULT.CYCLIC LR3 {{ cr.weights }} LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR10 ; INC LR3 1 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.ADD ; INC LR3 1 ;;
    SET LR7 CR0 ;;
input_channel:
{% for y in range(kh) %}{% for x in range(kw) %}{{ tap(y,x) }}{% endfor %}{% endfor %}
    INC LR5 {{ in0_d2 }} ; INC LR7 1 ; BLT.S LR7 {{ cr.cin }} input_channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR4 1 ; INC LR6 {{ stride }} ;;
    BLT.S LR4 {{ cr.sizes }}.H row ;;
    ADD LR2 LR2 {{ cr.weightstep }} ; INC LR15 1 ;
    BLT.S LR15 {{ cr.out0_d1 }} channel ;;
    HALT ;;
