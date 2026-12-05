{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro move(reg, delta) %}
{% for n in range(0, delta | abs, 255) %}
 {{ 'INC' if delta > 0 else 'DEC' }} {{ reg }} {{ [255, (delta | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ;;
row:
 SET LR4 CR0 ; SET LR5 LR2 ;;
col:
 SET LR6 CR0 ;;
 LD.MULT.CYCLIC LR6 {{ cr.weights }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.weights }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.weights }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; INC LR6 1 ;;
{% for ky in range(3) %}
{% for kx in range(3) %}
 SET LR9 LR5 ;;
 {{ move('LR9', (ky - 1) * in0_d3 + kx - 1) }}
{% if ky == 0 %}
 BEQ LR3 LR0 skip_{{ky}}_{{kx}} ;;
{% elif ky == 2 %}
 SET LR7 LR3 ;;
 INC LR7 1 ;;
 BGE.S LR7 {{ cr.in0_d2 }} skip_{{ky}}_{{kx}} ;;
{% endif %}
{% if kx == 0 %}
 BEQ LR4 LR0 skip_{{ky}}_{{kx}} ;;
{% elif kx == 2 %}
 SET LR8 LR4 ;;
 INC LR8 1 ;;
 BGE.S LR8 {{ cr.in0_d3 }} skip_{{ky}}_{{kx}} ;;
{% endif %}
 LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
 LD.MULT R0 LR6 {{ cr.weights }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR6 {{ cr.weights }} ; INC LR6 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR6 {{ cr.weights }} ; INC LR6 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; INC LR6 1 ;;
{% if ky != 1 or kx != 1 %}
 BEQ LR0 CR0 end_{{ky}}_{{kx}} ;;
skip_{{ky}}_{{kx}}:
 INC LR6 3 ;;
end_{{ky}}_{{kx}}:
{% endif %}
{% endfor %}
{% endfor %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR4 {{ stride }} ; INC LR5 {{ stride }} ;;
 INC LR1 1 ;;
 BLT.S LR4 {{ cr.in0_d3 }} col ;;
 {{ move('LR2', stride * in0_d3) }}
 INC LR3 {{ stride }} ;;
 BLT.S LR3 {{ cr.in0_d2 }} row ;;
 HALT ;;
