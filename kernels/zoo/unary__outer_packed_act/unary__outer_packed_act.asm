{% if chunks == 1 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; DEC LR2 1 ;;
plane_fast:
{% if groups > 1 %}
{% if groups <= 32 %}
{% macro fast_row() %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.normal }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endmacro %}
{% for i in range(groups - 1) %}{{ fast_row() }}{% endfor %}
{% else %}
    SET LR3 CR0 ;;
group_fast:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.normal }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.group_end }} group_fast ;;
{% endif %}
{% endif %}
    BLT.S LR5 {{ cr.plane_end }} more_planes ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; HALT ;;
more_planes:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; B plane_fast ;;
{% else %}
{% macro row(ds) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% macro group(last) %}
{% if chunks > 1 %}
{% if chunks <= 32 %}
{% for i in range(chunks - 1) %}{{ row(cr.full) }}{% endfor %}
{% else %}
    SET LR4 CR0 ;;
chunk_{{ 'tail' if last else 'normal' }}:
    {{ row(cr.full) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.chunk_end }} chunk_{{ 'tail' if last else 'normal' }} ;;
{% endif %}
{% endif %}
    {{ row(cr.tail if last else cr.normal) }}
{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ;;
plane:
{% if groups > 1 %}
    SET LR3 CR0 ;;
group_loop:
    {{ group(false) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.group_end }} group_loop ;;
{% endif %}
    {{ group(true) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.plane_end }} plane ;;
    HALT ;;
{% endif %}
