{% macro row(ds, zero=false, branch=false) %}
    MULT.RC.VE LR0 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if branch %}; INC LR4 1 ; BLT.S LR4 {{ cr.group_limit }} group_loop{% endif %} ;;
{% endmacro %}
{% macro group(final, looping=true) %}
{% set nrows = (in0_d3 * 9 + 127) // 128 %}
{% set valid = in0_d3 * ((in0_d2 - 1) % 9 + 1) if final else in0_d3 * 9 %}
{% for base in range(0,nrows,32) %}
{% for i in range(base, [base+32,nrows]|min) %}
{% set branch = looping and not final and i == nrows - 1 %}
{% if i * 128 >= valid %}{{ row(cr.zero, true, branch) }}
{% elif (i + 1) * 128 > valid %}{{ row(cr.final_tail if final else cr.normal_tail, false, branch) }}
{% else %}{{ row(cr.active, false, branch) }}{% endif %}
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
plane:
{% if in0_d2 > 9 %}
{% if (in0_d2 + 8) // 9 - 1 <= 32 and ((in0_d2 + 8) // 9) * ((in0_d3 * 9 + 127) // 128) <= 400 %}
{% for g in range((in0_d2 + 8) // 9 - 1) %}
    {{ group(false, false) }}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
group_loop:
    {{ group(false) }}
{% endif %}
{% endif %}
    {{ group(true) }}
{% if in0_d0 * in0_d1 > 1 %}    INC LR3 1 ; BLT.S LR3 {{ cr.planes_limit }} plane ;;{% endif %}
    HALT ;;
