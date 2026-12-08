{% macro copy(ds) %}MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endmacro %}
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
{% set regular_full = (in0_d3 * 9 - 1) // 128 %}
{% set final_valid = in0_d3 * ((in0_d2 - 1) % 9 + 1) %}
{% set final_full = (final_valid - 1) // 128 %}
{% set final_zero = (in0_d3 * 9 + 127) // 128 - (final_valid + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
plane:
{% if (in0_d2 + 8) // 9 <= 32 and regular_full <= 32 and ((in0_d2 + 8) // 9 - 1) * (regular_full + 1) <= 200 %}
{% for group_index in range((in0_d2 + 8) // 9 - 1) %}
    {{ copies(regular_full, cr.regular_full_last, cr.active, 'regular_full') }}
    {{ copy(cr.regular_tail) }} ;;
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
group:
    BEQ LR3 {{ cr.group_last }} final_group ;;
    {{ copies(regular_full, cr.regular_full_last, cr.active, 'regular_full') }}
    {{ copy(cr.regular_tail) }} ; INC LR3 1 ; BEQ CR0 CR0 group ;;
final_group:
{% endif %}
    {{ copies(final_full, cr.final_full_last, cr.active, 'final_full') }}
{% if final_zero == 0 %}
    {{ copy(cr.final_tail) }} ; INC LR4 1 ; BLT.S LR4 {{ cr.plane_last }} plane ;;
{% else %}
    {{ copy(cr.final_tail) }} ;;
{% if final_zero <= 32 %}
{% for i in range(final_zero) %}
    {{ copy(cr.zero) }}{% if i == final_zero - 1 %} ; INC LR4 1 ; BLT.S LR4 {{ cr.plane_last }} plane{% endif %} ;;
{% endfor %}
{% else %}
    {{ copies(final_zero, cr.final_zero_last, cr.zero, 'final_zero') }}
    INC LR4 1 ; BLT.S LR4 {{ cr.plane_last }} plane ;;
{% endif %}
{% endif %}
    HALT ;;
