{% set p = [in0_d2, [1, 128 // in0_d3] | max] | min %}
{% set groups = (in0_d2 + p - 1) // p %}
{% macro product(ds, next) %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.outstep }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.outstep }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.outstep }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if next %}; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR14 CR0 ;;
    DEC LR0 1 ; DEC LR2 1 ; SET LR1 CR0 ;;
    SET LR3 CR0 ; SET LR12 CR0 ;;
channel:
    LD.MULT R0 LR12 {{ cr.in1 }} ; SET LR11 LR1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ; INC.MODP2 LR11 CR0 7 ;;
{% for g in range(groups) %}
    {{ product(cr.pairds ~ ('.H' if loop.last else '.L'), not loop.last) }}
{% endfor %}
    INC LR1 1 ; INC LR3 1 ;;
    SET LR11 LR1 ;;
    INC.MODP2 LR11 CR0 7 ;;
    BNE LR11 CR0 no_wrap ;;
    INC LR12 1 ;;
no_wrap:
    BLT.S LR3 {{ cr.channels }} channel ;;
    HALT ;;
