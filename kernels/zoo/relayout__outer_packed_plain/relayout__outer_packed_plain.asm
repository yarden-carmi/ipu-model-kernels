{% macro copy(ds) %}MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if chunks > 1 %}
pixel:
{% if chunks - 1 <= 32 %}
{% for c in range(chunks - 1) %}
    {{ copy(cr.active) }} ;;
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
chunk:
    {{ copy(cr.active) }} ; INC LR3 1 ; BLT.S LR3 {{ cr.chunklast }} chunk ;;
{% endif %}
    {{ copy(cr.tail) }} ; BLT.S LR2 {{ cr.last }} pixel ;;
{% else %}
pixel:
    {{ copy(cr.tail) }} ; BLT.S LR2 {{ cr.last }} pixel ;;
{% endif %}
    HALT ;;
