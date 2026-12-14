    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR15 CR0 ;;
channel:
    SET LR10 CR0 ;;
width:
    SET LR4 LR3 ; SET LR9 CR0 ;;
{% macro chunk(label, count, mask) %}
    SET LR6 CR0 ;;
{{ label }}:
    SET LR8 LR4 ; SET LR7 LR2 ;;
{% if out0_d1 <= 32 %}
{% for i in range(out0_d1 - 1) %}
    BLT.S LR8 {{ cr.height }} {{ label }}_normalized ;;
    SUB LR8 LR8 {{ cr.height }} ; ADD LR7 LR7 {{ cr.plane_rows }} ;;
{% endfor %}
{% else %}
{{ label }}_normalize:
    BLT.S LR8 {{ cr.height }} {{ label }}_normalized ;;
    SUB LR8 LR8 {{ cr.height }} ; ADD LR7 LR7 {{ cr.plane_rows }} ; B {{ label }}_normalize ;;
{% endif %}
{{ label }}_normalized:
    ADD LR7 LR7 LR10 ;;
{% if in0_d2 > 128 %}
{{ label }}_chunk:
    BLT.S LR8 LR12 {{ label }}_ready ;;
    SUB LR8 LR8 LR12 ; INC LR7 1 ; B {{ label }}_chunk ;;
{{ label }}_ready:
{% endif %}
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.mask }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.mask }}.H ; LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.EE LR8 {{ cr.neg_one }} 0 LR0 {{ cr.mask }}.H {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.mask }}.H ; ADD LR4 LR4 {{ cr.channels }} ;;
    INC LR6 1 ;;
    BLT.S LR6 {{ count }} {{ label }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
{% if out0_d2 > 128 %}
    INC LR9 1 ;;
full_chunk:
    {{ chunk('full_element', 'LR12', cr.mask ~ '.L') }}
    INC LR9 1 ;;
    BLT.S LR9 LR13 full_chunk ;;
{% endif %}
    {{ chunk('last_element', 'LR11', cr.tail ~ '.L') }}
    ADD LR10 LR10 LR13 ;;
    BLT.S LR10 {{ cr.plane_rows }} width ;;
    INC LR3 1 ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.channels }} channel ;;
    ADD LR2 LR2 {{ cr.batch_rows }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.batches }} batch ;;
    HALT ;;
