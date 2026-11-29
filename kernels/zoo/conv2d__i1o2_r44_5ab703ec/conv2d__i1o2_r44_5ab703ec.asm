{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set cb = (in0_d1 + 127) // 128 %}
{% macro init() %}
 LD.MULT R0 LR7 {{cr.weights}} ; SET LR6 CR0 ;;
 MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; SET LR11 LR7 ;;
 INC LR11 1 ;;
 LD.MULT R0 LR11 {{cr.weights}} ;;
 MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
{% endmacro %}
{% macro tap(y,x) %}
 BLT.S LR9 CR0 skip_{{y}}_{{x}} ;;
 BGE.S LR9 {{cr.input_hw}}.L skip_{{y}}_{{x}} ;;
 {% for c in range(cb) %}
 LD.MULT R0 LR10 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ; INC LR11 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR6 {{ds}} ; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ; INC LR11 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR6 {{ds}} ; INC LR10 1 {% if c + 1 == cb %}; INC LR9 1 ; B end_{{y}}_{{x}} {% endif %};;
 {% endfor %}
skip_{{y}}_{{x}}:
 INC LR11 {{2 * cb}} ; INC LR10 {{cb}} ; INC LR9 1 ;;
end_{{y}}_{{x}}:
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
 SET LR4 CR0 ;;
 {% if padding %} DEC LR4 {{padding}} ; DEC LR12 {{padding * (in0_d3 + 1) * cb}} ;; {% endif %}
output_x:
 SET LR1 CR0 ; SET LR7 CR0 ;;
output_channel:
 SET LR3 CR0 ; SET LR5 LR12 ;;
 {% if padding %} DEC LR3 {{padding}} ;; {% endif %}
 {{init()}}
output_y:
 SET LR8 LR3 ; SET LR10 LR5 ; SET LR11 LR7 ;;
 INC LR11 1 ;;
 {% for y in range(kh) %}
 SET LR9 LR4 ;;
 BLT.S LR8 CR0 skip_y_{{y}} ;;
 BGE.S LR8 {{cr.input_hw}}.H skip_y_{{y}} ;;
 {% for x in range(kw) %}{{tap(y,x)}}{% endfor %}
 B end_y_{{y}} ;;
skip_y_{{y}}:
 INC LR11 {{2 * cb * kw}} ; INC LR10 {{cb * kw}} ;;
end_y_{{y}}:
 {% if y + 1 < kh %} INC LR8 1 ; INC LR10 {{(in0_d3 - kw) * cb}} ;; {% endif %}
 {% endfor %}
 INC LR6 1 ; INC LR3 {{stride}} ; INC LR5 {{stride * in0_d3 * cb}} ;;
 BLT.S LR3 {{cr.ends}}.H output_y ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.last_ds}}.L {{qo}} {{cr.out0}} LR2 ;;
 INC LR2 1 ; INC LR1 1 ; INC LR7 {{2 + 2 * kh * kw * cb}} ;;
 BLT.S LR1 {{cr.out_channels}} output_channel ;;
 INC LR4 {{stride}} ; INC LR12 {{stride * cb}} ;;
 BLT.S LR4 {{cr.ends}}.L output_x ;;
 HALT ;;
