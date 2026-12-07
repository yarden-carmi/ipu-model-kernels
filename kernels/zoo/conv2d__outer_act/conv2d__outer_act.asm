{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set cb = (in0_d1 + 127) // 128 %}
{% macro tap(y, x) %}
 {% if x == 0 %}BLT.S LR4 CR0 skip_{{y}}_{{x}} ;;{% endif %}
 {% if x == 2 %}BGE.S LR9 {{cr.ends}}.L skip_{{y}}_{{x}} ;;{% endif %}
 {% for c in range(cb) %}
 LD.MULT R0 LR10 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ; INC LR11 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR6 {{ds}} ; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ; INC LR11 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR6 {{ds}} ; INC LR10 1{% if x != 1 and loop.last %} ; B end_{{y}}_{{x}}{% endif %} ;;
 {% endfor %}
 {% if x != 1 %}
 skip_{{y}}_{{x}}:
 INC LR11 {{2 * cb}} ; INC LR10 {{cb}} ;;
 end_{{y}}_{{x}}:
 {% endif %}
{% endmacro %}
{% macro offset(reg, value) %}
 {% for n in range(0, value | abs, 255) %}
 {{ 'INC' if value > 0 else 'DEC' }} {{reg}} {{[255, (value | abs) - n] | min}} ;;
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR7 CR0 ;;
output_channel:
 SET LR3 CR0 ; SET LR5 CR0 ;; DEC LR3 1 ;;
 {{offset('LR5', -(in0_d3 + 1) * cb)}}
output_group:
 LD.MULT R0 LR7 {{cr.weights}} ; SET LR6 CR0 ; SET LR12 CR0 ;;
 MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; SET LR11 LR7 ;;
 INC LR11 1 ;;
 LD.MULT R0 LR11 {{cr.weights}} ;;
 MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
output_row:
 SET LR4 CR0 ;; DEC LR4 1 ;;
output_pixel:
 SET LR8 LR3 ; SET LR10 LR5 ; SET LR11 LR7 ;;
 INC LR11 1 ; ADD LR9 LR4 CR1 ;;
 BLT.S LR8 CR0 boundary_pixel ;;
 INC LR8 1 ;;
 BGE.S LR8 {{cr.ends}}.H boundary_pixel ;;
 BLT.S LR4 CR0 boundary_pixel ;;
 BGE.S LR9 {{cr.ends}}.L boundary_pixel ;;
 LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ; INC LR11 1 ;;
 {% for y in range(3) %}
 {% for x in range(3) %}
 {% for c in range(cb) %}
 LD.MULT R0 LR10 {{cr.in0}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR6 {{ds}} ; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ; INC LR11 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR6 {{ds}} ; INC LR10 {{1 + (in0_d3 - 3) * cb if x == 2 and loop.last and y < 2 and (in0_d3 - 3) * cb < 255 and in0_d3 > 3 else 1}}{% if y == 2 and x == 2 and loop.last %} ; B end_row_2{% else %} ; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ; INC LR11 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {% if y < 2 and ((in0_d3 - 3) * cb >= 255 or in0_d3 < 3) %}{{offset('LR10', (in0_d3 - 3) * cb)}}{% endif %}
 {% endfor %}
 boundary_pixel:
 SET LR8 LR3 ;;
 {% for y in range(3) %}
 {% if y == 0 %}BLT.S LR8 CR0 skip_row_{{y}} ;;{% endif %}
 {% if y == 2 %}BGE.S LR8 {{cr.input_hw}}.H skip_row_{{y}} ;;{% endif %}
 {% for x in range(3) %}{{tap(y,x)}}{% endfor %}
 {% if y != 1 %}
 B end_row_{{y}} ;;
 skip_row_{{y}}:
 INC LR11 {{6 * cb}} ; INC LR10 {{3 * cb}} ;;
 end_row_{{y}}:
 {% endif %}
 {% if y < 2 %}
 {% if in0_d3 >= 3 and (in0_d3 - 3) * cb <= 255 %}
 INC LR8 1{% if in0_d3 > 3 %} ; INC LR10 {{(in0_d3 - 3) * cb}}{% endif %} ;;
 {% else %}
 INC LR8 1 ;;
 {{offset('LR10', (in0_d3 - 3) * cb)}}
 {% endif %}
 {% endif %}
 {% endfor %}
 INC LR6 1 ; INC LR4 1 ; INC LR5 {{cb}} ;;
 {% if out0_d3 > 128 %}
 BNE LR6 {{cr.block}} no_chunk_store ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;; INC LR2 1 ; SET LR6 CR0 ;;
 LD.MULT R0 LR7 {{cr.weights}} ; SET LR11 LR7 ; INC LR11 1 ;;
 MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{cr.weights}} ;;
 MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
 no_chunk_store:
 {% endif %}
 BLT.S LR4 {{cr.ends}}.L output_pixel ;;
 INC LR3 1 ; INC LR12 1 ;;
 BGE.S LR3 {{cr.ends}}.H last_group ;;
 BLT.S LR12 {{cr.pack}} output_row ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.row_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;; INC LR2 1 ; B output_group ;;
last_group:
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 INC LR2 1 ; INC LR1 1 ; INC LR7 {{2 + 18 * cb}} ;;
 BLT.S LR1 {{cr.out_channels}} output_channel ;;
 HALT ;;
