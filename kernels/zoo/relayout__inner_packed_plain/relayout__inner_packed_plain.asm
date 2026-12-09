{% macro copy(ds, zero=false, branch=false) %}
 MULT.RC.VE LR0 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if branch %}; INC LR4 1 ; BLT.S LR4 {{ cr.group_limit }} group_loop {% endif %} ;;
{% endmacro %}
{% macro group(final) %}
{% set nrows = (in0_d3 * 4 + 127) // 128 %}
{% set valid = in0_d3 * ((in0_d2 - 1) % 4 + 1) if final else in0_d3 * 4 %}
{% if nrows <= 32 %}
{% for i in range(nrows) %}
{% if i * 128 >= valid %}{{ copy(cr.zero, true, not final and loop.last) }}
{% elif (i + 1) * 128 >= valid %}{{ copy(cr.final_tail if final else cr.normal_tail, false, not final and loop.last) }}
{% else %}{{ copy(cr.active, false, not final and loop.last) }}{% endif %}
{% endfor %}
{% else %}
{% if valid > 128 %}
 SET LR5 CR0 ;;
full_{{ 'final' if final else 'normal' }}:
 {{ copy(cr.active) }}
 INC LR5 1 ; BLT.S LR5 {{ cr.final_loop if final else cr.normal_loop }} full_{{ 'final' if final else 'normal' }} ;;
{% endif %}
 {{ copy(cr.final_tail if final else cr.normal_tail, false, not final) }}
{% if final and nrows > (valid + 127) // 128 %}
 SET LR5 CR0 ;;
padding:
 {{ copy(cr.zero, true) }}
 INC LR5 1 ; BLT.S LR5 {{ cr.padding_loop }} padding ;;
{% endif %}
{% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
plane:
{% if in0_d2 > 4 %}
 SET LR4 CR0 ;;
group_loop:
 {{ group(false) }}
{% endif %}
 {{ group(true) }}
{% if in0_d0 * in0_d1 > 1 %} INC LR3 1 ; BLT.S LR3 {{ cr.planes_limit }} plane ;; {% endif %}
 HALT ;;
