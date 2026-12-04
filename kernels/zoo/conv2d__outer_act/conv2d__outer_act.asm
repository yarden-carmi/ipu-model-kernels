{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set cb = (in0_d1 + 127) // 128 %}
{% macro tap(y, x) %}
 BLT.S LR8 CR0 skip_{{y}}_{{x}}{% if x == 0 %} ; SET LR9 LR4{% endif %} ;;
 BGE.S LR8 {{cr.input_hw}}.H skip_{{y}}_{{x}} ;;
 BLT.S LR9 CR0 skip_{{y}}_{{x}} ;;
 BGE.S LR9 {{cr.input_hw}}.L skip_{{y}}_{{x}} ;;
 {% for c in range(cb) %}
 LD.MULT R0 LR10 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ; INC LR11 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR6 {{ds}} ; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ; INC LR11 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR6 {{ds}} ; INC LR10 1 ;;
 {% endfor %}
 B end_{{y}}_{{x}} ;;
 skip_{{y}}_{{x}}:
 INC LR11 {{2 * cb}} ; INC LR10 {{cb}} ;;
 end_{{y}}_{{x}}:
 INC LR9 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR7 CR0 ;;
output_channel:
 SET LR3 CR0 ; SET LR5 CR0 ;; DEC LR3 1 ; DEC LR5 {{(in0_d3 + 1) * cb}} ;;
output_group:
 LD.MULT R0 LR7 {{cr.weights}} ; SET LR6 CR0 ; SET LR12 CR0 ;;
 MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; SET LR11 LR7 ;;
 INC LR11 1 ;;
 LD.MULT R0 LR11 {{cr.weights}} ;;
 MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
output_row:
 SET LR4 CR0 ;; DEC LR4 1 ;;
output_pixel:
 SET LR8 LR3 ; SET LR10 LR5 ; SET LR11 LR7 ;; INC LR11 1 ;;
 {% for y in range(3) %}
 {% for x in range(3) %}{{tap(y,x)}}{% endfor %}
 {% if y < 2 %}INC LR8 1 ; INC LR10 {{(in0_d3 - 3) * cb}} ;;{% endif %}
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
