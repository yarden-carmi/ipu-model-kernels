{% macro copy(ds, branch=false, groupbranch=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if branch %}; INC LR3 1 ; BLT.S LR3 {{ cr.planes_limit }} plane{% elif groupbranch %}; INC LR4 1 ; BLT.S LR4 {{ cr.group_limit }} group_loop{% endif %} ;;
{% endmacro %}
{% macro group(final, branch=false, groupbranch=false) %}
{% set nrows = (in0_d1 * 4 + 127) // 128 %}
{% set valid = in0_d1 * (((in0_d2 - 1) % 4) + 1) if final else in0_d1 * 4 %}
{% if nrows <= 32 %}
{% for i in range(nrows) %}
{% if i * 128 >= valid %}{{ copy(cr.zero, branch and loop.last, groupbranch and loop.last) }}
{% elif (i + 1) * 128 >= valid %}{{ copy(cr.final_tail if final else cr.normal_tail, branch and loop.last, groupbranch and loop.last) }}
{% else %}{{ copy(cr.active, branch and loop.last, groupbranch and loop.last) }}{% endif %}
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
plane:
{% if (in0_d2 + 3) // 4 <= 32 and (in0_d1 * 4 + 127) // 128 <= 32 and ((in0_d2 + 3) // 4) * ((in0_d1 * 4 + 127) // 128) <= 400 %}
{% for g in range((in0_d2 + 3) // 4) %}
    {{ group(loop.last, loop.last) }}
{% endfor %}
{% else %}
{% if in0_d2 > 4 %}
{% set nrows_small = (in0_d1 * 4 + 127) // 128 <= 32 %}
    SET LR4 CR0 ;;
group_loop:
    {{ group(false, false, nrows_small) }}
{% if not nrows_small %}
    INC LR4 1 ; BLT.S LR4 {{ cr.group_limit }} group_loop ;;
{% endif %}
{% endif %}
    {{ group(true) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes_limit }} plane ;;
{% endif %}
    HALT ;;
