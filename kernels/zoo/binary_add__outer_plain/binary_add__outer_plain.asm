{% set chunks_c = (in0_d2 + 127) // 128 %}
{% set groups_c = out0_d0 * out0_d1 * out0_d3 %}
{% macro row(ds, prefetch, loop_label='') %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR6 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if prefetch %}; ADD LR1 LR1 {{ cr.step }} ; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %}{% if loop_label %}; INC LR7 1 ; BLT.S LR7 {{ cr.groups_m2 }} {{ loop_label }} {% endif %} ;;
{% endmacro %}
{% macro section(label, ds, tail=false) %}
{{ label }}:
    SET LR7 CR0 ; {% if tail %}SET LR1 {{ cr.lastchunk }} {% else %}SET LR1 LR8 {% endif %}; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if groups_c > 1 %}
{{ label }}_loop:
    {{ row(ds, true, label + '_loop') }}
{% endif %}
    {{ row(ds, false) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ;;
{% if chunks_c > 1 %}
full_entry:
    {{ section('full_sec', 'CR15.L') }}
    INC LR8 1 ; BLT.S LR8 {{ cr.chunks_m2 }} full_entry ;;
{% endif %}
    {{ section('tail_sec', cr.tail + '.L', true) }}
    HALT ;;
