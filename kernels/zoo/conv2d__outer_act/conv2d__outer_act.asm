{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set parts = 3 %}

{# A vertical column occupies a cyclic slot. Adjacent shifts have zero
   padding at the bottom; the first lane of the -1 tap is masked. #}
{% macro taps(first) %}
 SET LR11 CR1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; {{ 'ACC.ADD.FIRST' if first else 'ACC.ADD' }} ; INC LR7 1 ;;
 {% for rc in ['LR8','LR9','LR10'] %}
 {% for dy in [-1,0,1] %}
 LD.MULT R0 LR7 {{ cr.weights }} ;;
 MULT.RC.VV {{ rc }} R0 0 {{ 'LR11' if dy == -1 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1{% if dy != -1 %} ; INC {{ rc }} 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 DEC LR8 2 ; DEC LR9 2 ; DEC LR10 2 ;;
{% endmacro %}

 SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
 INC LR13 1 ;;
 channel:
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 LR15 ;;
 SET LR5 LR15 ; SET LR6 LR15 ; ADD LR15 LR15 {{ cr.width_out }} ;;
 ADD LR15 LR15 {{ cr.width_out }} ;;
 DEC LR4 1 ; INC LR6 1 ; SET LR9 CR0 ;;
 INC LR9 127 ; SET LR10 CR0 ; SET LR8 CR0 ;;
 INC LR10 255 ; DEC LR8 1 ;;
 LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ; B first_column ;;
 column:
 LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
 first_column:
 INC LR9 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR9 ;;
 INC LR10 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR10 ;;
 DEC LR10 1 ; DEC LR9 1 ; SET LR7 LR13 ;;
 {% for p in range(parts) %}{{ taps(p == 0) }}{% endfor %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ qo }} {{ cr.columns }} LR3 ; INC LR4 2 ; INC LR5 2 ; INC LR6 2 ;;
 INC LR3 1 ; BLT.S LR5 LR15 column ;;
 SET LR13 LR7 ; SET LR6 CR0 ; SET LR5 CR0 ;;
 SET LR9 CR0 ; SET LR12 CR0 ;;
 INC LR12 8 ; INC LR9 128 ;;

 {# Gather runs of up to eight even lanes, splitting at column and row
    boundaries. The source stays in R0 across output row boundaries. #}
 load_column:
 LD.MULT R0 LR6 {{ cr.columns }} ; SET LR4 CR0 ; SET LR8 {{ cr.height_out }} ;;
 gather:
 SET LR10 LR12 ; BLT.S LR8 LR12 short_column ;;
 B bound_row ;;
 short_column:
 SET LR10 LR8 ;;
 bound_row:
 BLT.S LR10 LR9 indices ;;
 SET LR10 LR9 ;;
 indices:
 SUB LR11 LR12 LR10 ; SET LR0 {{ cr.dst_lo }} ; SET LR1 {{ cr.dst_hi }} ;;
 ADD LR0 LR0 {{ cr.dst_lo }} ; ADD LR1 LR1 {{ cr.dst_hi }} ; SUB LR7 LR5 LR11 ;;
 SET LR2 {{ cr.dst_lo }} ; SET LR3 {{ cr.dst_hi }} ;;
 ADDB LRD2 LR7 ; ADD LR7 LR11 LR11 ;;
 SUB LR7 LR4 LR7 ; SUB LR8 LR8 LR10 ; SUB LR9 LR9 LR10 ;;
 ADDB LRD0 LR7 ; ADD LR4 LR4 LR10 ; ADD LR5 LR5 LR10 ;;
 MULT.VE LR7 CR1 0 LR7 {{ full }} {{ qo }} ; ACC.RESHAPE LRD0 LRD2 LR11 ; SET LR7 CR0 ; ADD LR4 LR4 LR10 ; BNE LR9 CR0 next_run ;;
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ qo }} {{ cr.out0 }} LR14 ;;
 INC LR14 1 ; SET LR5 CR0 ; INC LR9 128 ;;
 next_run:
 BNE LR8 CR0 gather ;;
 INC LR6 1 ;;
 BLT.S LR6 {{ cr.width_out }} load_column ;;
 {% if (out0_d2 * out0_d3) % 128 %}
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR14 ;;
 INC LR14 1 ;;
 {% endif %}
 BLT.S LR13 {{ cr.weight_rows }} channel ;;
 HALT ;;
