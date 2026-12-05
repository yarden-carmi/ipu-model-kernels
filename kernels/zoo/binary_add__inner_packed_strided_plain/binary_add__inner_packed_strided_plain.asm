{% macro elem_loop(c) %}
el{{ c }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ;;
    INC LR3 1 ; ADD LR1 LR1 {{ cr.sq }} ; ADD LR2 LR2 {{ cr.sr }} ;;
    BLT.S LR2 {{ cr.lane }} el_ok{{ c }} ;;
    SUB LR2 LR2 {{ cr.lane }} ; INC LR1 1 ;;
el_ok{{ c }}:
    BLT.S LR3 {{ cr.lane }} el{{ c }} ;;
{% endmacro %}
{% macro row(c) %}
    SET LR1 LR5 ; SET LR2 LR6 ; SET LR3 CR0 ;;
{% for i in range(c) %}
    ADD LR1 LR1 {{ cr.S }} ;;
{% endfor %}
    {{ elem_loop(c) }}
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ;;
d1_loop:
{% for c in range(out0_d2 // 128) %}
    {{ row(c) }}
{% endfor %}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.lane }} d1_next ;;
    SET LR6 CR0 ; INC LR5 1 ;;
d1_next:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.S }} d1_loop ;;
    BGE.S LR4 {{ cr.padlim }} done ;;
pad:
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.padlim }} pad ;;
done:
    HALT ;;
