{% macro product(ds) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
{% if in0_d3 <= 128 and in1_d2 == 1 and in1_d0 == 1 %}
{% if in0_d0 * in0_d1 * in0_d2 <= 32 %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; DEC LR0 1 ; DEC LR1 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ;;
{% for i in range(in0_d0 * in0_d1 * in0_d2) %}
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if not loop.last %}; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 {% else %}; HALT {% endif %} ;;
{% endfor %}
{% else %}
    DEC LR0 1 ; DEC LR1 1 ; SET LR2 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ;;
    SET LR3 CR1 ;;
fast_loop:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR0 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.rows }} fast_loop ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endif %}
{% if in0_d0 * in0_d1 * in0_d2 > 32 %}    HALT ;;{% endif %}
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    DEC LR0 1 ; DEC LR1 1 ; SET LR3 CR1 ;;
    SET LR7 CR0 ;;
batch:
{% if in1_d0 == 1 %}
    SET LR7 CR0 ;;
{% endif %}
    SET LR4 CR1 ;;
height:
    SET LR5 CR1 ;;
channel:
    SET LR2 LR7 ;;
    DEC LR2 1 ; SET LR6 CR1 ;;
{% if in0_d3 > 128 %}
chunk:
    {{ product(cr.full) }}
    INC LR6 1 ; BLT.S LR6 {{ cr.chunks }} chunk ;;
{% endif %}
    {{ product(cr.tail) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.channels }} channel ;;
{% if in1_d2 > 1 %}
    ADD LR7 LR7 {{ cr.chunks }} ;
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{ cr.height }} height ;;
{% if in1_d2 == 1 and in1_d0 > 1 %}
    ADD LR7 LR7 {{ cr.chunks }} ;;
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.batches }} batch ;;
    HALT ;;
{% endif %}
