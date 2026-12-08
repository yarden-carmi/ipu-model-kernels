{% macro copy(ds) %}MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endmacro %}
{% macro last_copy(ds) %}MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1{% endmacro %}
{% macro copies(n, bound, ds, label) %}
{% if n <= 32 %}
{% for i in range(n) %}
    {{ copy(ds) }} ;;
{% endfor %}
{% else %}
    SET LR5 CR0 ;;
{{ label }}:
    {{ copy(ds) }} ; INC LR5 1 ; BLT.S LR5 {{ bound }} {{ label }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% if in0_d0 * in0_d1 > 1 %}SET LR4 CR0 ; {% endif %}DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
plane:
{% if groups > 1 %}
{% if groups - 1 <= 32 and group_rows <= 32 and (groups - 1) * group_rows <= 200 %}
{% for g in range(groups - 1) %}
    {{ copies(group_rows - 1, cr.full_count_last, cr.active, 'regular_full') }}
    {{ copy(cr.regular_mask) }} ;;
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
group:
    {{ copies(group_rows - 1, cr.full_count_last, cr.active, 'regular_full') }}
    {{ copy(cr.regular_mask) }} ; INC LR3 1 ; BLT.S LR3 {{ cr.group_last }} group ;;
{% endif %}
{% endif %}
    {{ copies(final_count - 1, cr.final_count_last, cr.active, 'final_full') }}
{% if group_rows == final_count and in0_d0 * in0_d1 > 1 %}
    {{ copy(cr.final_mask) }} ; INC LR4 1 ; BLT.S LR4 {{ cr.plane_last }} plane ;;
{% elif in0_d0 * in0_d1 == 1 and group_rows == final_count %}
    {{ last_copy(cr.final_mask) }} ;;
{% else %}
    {{ copy(cr.final_mask) }} ;;
    {{ copies(group_rows - final_count, cr.padding_last, 'CR0', 'final_padding') }}
{% if in0_d0 * in0_d1 > 1 %}
    INC LR4 1 ; BLT.S LR4 {{ cr.plane_last }} plane ;;
{% endif %}
{% endif %}
    HALT ;;
