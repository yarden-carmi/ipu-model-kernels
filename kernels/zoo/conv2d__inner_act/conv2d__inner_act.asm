{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro tap(k) %}
 BLT.S LR8 LR3 zero_{{ k }} ;;
 BGE.S LR8 LR12 zero_{{ k }} ;;
 LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
 B loaded_{{ k }} ;;
 zero_{{ k }}:
 LD.MULT.CYCLIC LR0 {{ cr.zero }} LR0 ;;
 loaded_{{ k }}:
 LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ;;
 MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR6 {{ ds }} ; LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ;;
 MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR6 {{ ds }} ; INC LR8 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
 SET LR4 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
 SET LR10 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
 SET LR14 CR0 ; SET LR15 CR0 ; INC LR1 128 ;;
 DEC LR15 16 ;;
 LD.MULT.CYCLIC LR0 {{ cr.zero }} LR1 ;;
channel:
 SET LR2 LR3 ; SET LR12 LR3 ; SET LR6 CR0 ;;
 DEC LR2 1 ; INC LR12 {{ in0_d2 }} ;;
pixel:
 SET LR7 LR5 ; SET LR8 LR2 ;;
 DEC LR7 1 ;;
 {% for p in range(2) %}
 LD.MULT.CYCLIC LR11 {{ cr.biasrows }} LR0 ;;
 INC LR11 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; {{ 'AGG.SUM.FIRST' if p == 0 else 'AGG.SUM' }} LR6 {{ ds }} ;;
 {% endfor %}
 DEC LR11 2 ;;
 {% for k in range(3) %}{{ tap(k) }}{% endfor %}
 INC LR2 {{ stride }} ; INC LR6 1 ; BLT.S LR6 {{ cr.y_last }} pixel ;;
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
 INC LR4 1 ;;
 INC LR7 1 ;;
 SET LR5 LR7 ; INC LR3 {{ in0_d2 }} ; INC LR10 1 ;;
 INC LR11 2 ; BLT.S LR10 {{ cr.c_last }} channel ;;
 SET LR3 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 INC LR9 1 ;;
 BGE.S LR9 {{ cr.x_count }} done ;;
 BNE LR15 CR0 no_wrap ;;
 SUB LR14 LR14 {{ cr.reset }} ; INC LR13 16 ; SET LR15 CR0 ;;
 DEC LR15 16 ;;
 no_wrap:
 ADD LR14 LR14 {{ cr.step }} ; INC LR15 {{ stride }} ;;
 {% if (out0_d3 - 1) * stride + 1 >= in0_d3 %}
 SET LR2 {{ cr.x_count }} ;;
 DEC LR2 1 ;;
 BNE LR9 LR2 not_last ;;
 SET LR14 {{ cr.reset }} ;;
 {% for _ in range(cout * 6 // 255) %}INC LR14 255 ;;{% endfor %}
 {% if (cout * 6) % 255 %}INC LR14 {{ (cout * 6) % 255 }} ;;{% endif %}
 not_last:
 {% endif %}
 SET LR5 LR14 ; B channel ;;
 done:
 HALT ;;
