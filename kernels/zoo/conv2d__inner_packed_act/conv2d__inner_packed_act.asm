{% set pack = [1, 128 // in0_d3]|max %}
{% set block = pack if stride == 1 else [1, pack // 2]|max %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}

{% macro tap(s, p, k) %}
 SET LR8 LR2 ; LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ;;
 {% set offset = (s * stride + k - 1) // pack %}
 {% if offset < 0 %}DEC LR8 {{ -offset }} ;;{% elif offset > 0 %}INC LR8 {{ offset }} ;;{% endif %}
 BLT.S LR8 LR3 zero_{{s}}_{{p}}_{{k}} ;;
 BGE.S LR8 LR12 zero_{{s}}_{{p}}_{{k}} ;;
 LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
 B loaded_{{s}}_{{p}}_{{k}} ;;
 zero_{{s}}_{{p}}_{{k}}:
 LD.MULT.CYCLIC LR0 {{ cr.zero }} LR0 ;;
 loaded_{{s}}_{{p}}_{{k}}:
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM {{ 'LR6' if p == 0 else 'LR7' }} {{ ds }} ; LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM {{ 'LR6' if p == 0 else 'LR7' }} {{ ds }} ;;
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
 SET LR4 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
channel:
 SET LR11 CR0 ; SET LR12 LR3 ;;
 INC LR12 {{ in0_d2 // pack }} ;;
column_pair:
 SET LR2 LR3 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 INC LR7 {{ out0_d2 }} ; SET LR10 CR0 ;;
y_block:
 SET LR5 LR4 ;;
 DEC LR5 1 ;;
 {% for s in range(block) %}
 {% for p in range(2) %}
 LD.MULT.CYCLIC LR13 {{ cr.biasrows }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM.FIRST {{ 'LR6' if p == 0 else 'LR7' }} {{ ds }} ; INC LR13 1 ;;
 LD.MULT.CYCLIC LR13 {{ cr.biasrows }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM {{ 'LR6' if p == 0 else 'LR7' }} {{ ds }} ; DEC LR13 1 ;;
 {% for k in range(3) %}{{ tap(s,p,k) }}{% endfor %}
 {% endfor %}
 INC LR6 1 ; INC LR7 1 ;;
 {% endfor %}
 INC LR2 {{ block * stride // pack }} ; INC LR10 {{ block }} ;;
 BLT.S LR10 {{ cr.y_count }} y_block ;;
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 SET LR4 LR5 ; INC LR1 1 ; INC LR11 1 ;;
 INC LR4 1 ;;
 BLT.S LR11 {{ cr.x_pairs }} column_pair ;;
 SET LR3 LR12 ; INC LR13 2 ; INC LR14 1 ;;
 BLT.S LR14 {{ cr.channels }} channel ;;
 HALT ;;
