{% set chunks = (in0_d3 + 127) // 128 %}
{% set packed_chunks = (4 * in0_d3 + 127) // 128 %}
{% macro output(slot, chunk) %}
    SET LR3 LR1 ; SET LR4 CR0 ; INC LR2 1 ; LD.MULT R1 LR2 {{ cr.operand }} ;;
    INC LR3 {{ (slot * in0_d3 + chunk * 128) // 128 }} ; INC LR4 {{ (slot * in0_d3 + chunk * 128) % 128 }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR5 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR5 128 ; DEC LR2 1 ;;
group:
{% for slot in range(4) %}
    {% for chunk in range(chunks) %}
    {{ output(slot, chunk) }}
    {% endfor %}
{% endfor %}
    INC LR1 {{ packed_chunks }} ; INC LR6 1 ; BLT.S LR6 {{ cr.groups }} group ;;
    HALT ;;
