{# Both ports use the same packed rows, including channel boundaries. #}
{% macro copy_row(next_row) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 {% if next_row %}; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR2 {{lr.loop_limit}} copy {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR2 1 ;;
{% if in0_d0 * in0_d1 * ((in0_d2 + 1) // 2) * ((2 * in0_d3 + 127) // 128) > 1 %}
copy:
    {{ copy_row(true) }}
{% endif %}
    {{ copy_row(false) }}
    HALT ;;
