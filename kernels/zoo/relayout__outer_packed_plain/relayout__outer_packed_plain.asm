{% macro copy(ds, branch=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if branch %}; INC LR4 1 ; BLT.S LR4 {{ cr.group_limit }} group_loop{% endif %} ;;
{% endmacro %}
{% macro group(final) %}
{% set nrows = (in0_d1 * 2 + 127) // 128 %}
{% set valid = in0_d1 * ((in0_d2 - 1) % 2 + 1) if final else in0_d1 * 2 %}
{% if nrows <= 32 %}
{% for i in range(nrows) %}
{% set branch = not final and i == nrows - 1 %}
{% if i * 128 >= valid %}{{ copy(cr.zero, branch) }}
{% elif (i + 1) * 128 > valid %}{{ copy(cr.final_tail if final else cr.normal_tail, branch) }}
{% else %}{{ copy(cr.active, branch) }}{% endif %}
{% endfor %}
{% else %}
{% if valid > 128 %}
    SET LR5 CR0 ;;
full_{{ 'final' if final else 'normal' }}:
    {{ copy(cr.active) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.final_loop_limit if final else cr.loop_limit }} full_{{ 'final' if final else 'normal' }} ;;
{% endif %}
    {{ copy(cr.final_tail if final else cr.normal_tail) }}
{% if final and nrows > (valid + 127) // 128 %}
    SET LR5 CR0 ;;
padding:
    {{ copy(cr.zero) }}
    INC LR5 1 ; BLT.S LR5 LR8 padding ;;
{% endif %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if in0_d1 * 2 % 128 == 0 and in0_d2 % 2 == 0 %}
flat:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.row_limit }} flat ;;
{% else %}
plane:
{% if in0_d2 > 2 %}
    SET LR4 CR0 ;;
group_loop:
    {{ group(false) }}
{% if (in0_d1 * 2 + 127) // 128 > 32 %}    INC LR4 1 ; BLT.S LR4 {{ cr.group_limit }} group_loop ;;{% endif %}
{% endif %}
    {{ group(true) }}
{% if in0_d0 > 1 %}    INC LR3 1 ; BLT.S LR3 {{ cr.planes_limit }} plane ;;{% endif %}
{% endif %}
    HALT ;;
