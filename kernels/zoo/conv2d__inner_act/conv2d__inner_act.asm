{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set candidate = [1, 128 // out0_d3]|max %}
{% set pack = candidate if out0_d2 % candidate == 0 else 1 %}
{% macro adjust(reg, n) %}
{% for i in range(0, n|abs, 255) %}{{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, n|abs-i]|min }} ;;{% endfor %}
{% endmacro %}
{% macro bias() %}
{% for i in range(1) %}
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ; INC LR13 1 ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM{{ '.FIRST' if i == 0 else '' }} LR7 {{ full }} ;;
{% endfor %}
{% endmacro %}
{% macro taprow(row, tag) %}
{% if tag == 'top' %}BEQ LR5 CR0 skip_top ;;{% endif %}
{% if tag == 'bottom' %}BGE.S LR5 {{ cr.last_input }} skip_bottom ;;{% endif %}
 LD.MULT.CYCLIC {{ row }} {{ cr.in0 }} LR1 ;;
 LD.MULT R0 LR13 {{ cr.weights }} ; INC LR13 1 ;;
{% for part in range(5 if tag != 'bottom' else 3) %}
 MULT.RC.VV LR1 {{ 'R0' if part % 2 == 0 else 'R1' }} 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} {% if not loop.last %}; LD.MULT {{ 'R1' if part % 2 == 0 else 'R0' }} LR13 {{ cr.weights }} ; INC LR13 1 {% endif %};;
{% endfor %}
{% if tag != 'middle' %}
 B end_{{ tag }} ;;
 skip_{{ tag }}:
 INC LR13 {{ 5 if tag == 'top' else 3 }} ;;
 end_{{ tag }}:
{% endif %}
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
 INC LR1 128 ; SET LR8 CR0 ; SET LR12 CR0 ;;
 SET LR14 CR0 ;;
channel:
 SET LR9 CR0 ; SET LR11 CR0 ; SET LR7 CR0 ;;
 SET LR5 CR0 ;;
output_row:
 SET LR13 LR12 ; SET LR10 CR0 ; SET LR2 LR4 ;;
 DEC LR13 1 ;;
 DEC LR2 1 ; SET LR3 LR4 ;;
 INC LR3 1 ;;
pixel:
 {{ bias() }}
 {{ taprow('LR2', 'top') }}
 {{ taprow('LR4', 'middle') }}
 {{ taprow('LR3', 'bottom') }}
 INC LR7 1 ; INC LR10 1 ;;
 BLT.S LR7 {{ cr.pack }} no_store ;;
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
 INC LR14 1 ; SET LR7 CR0 ;;
 no_store:
 BLT.S LR10 {{ cr.out0_d3 }} pixel ;;
 INC LR9 1 ; INC LR5 {{ stride }} ;;
 INC LR4 {{ stride }} ;;
 BLT.S LR9 {{ cr.out0_d2 }} output_row ;;
 {% if (out0_d2 * out0_d3) % 128 %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
 INC LR14 1 ;;
 {% endif %}
 {{ adjust('LR4', in0_d2 - stride * out0_d2) }}
 {{ adjust('LR12', out0_d3 * 14) }}
 INC LR8 1 ;;
 BLT.S LR8 {{ cr.out0_d1 }} channel ;;
 HALT ;;
