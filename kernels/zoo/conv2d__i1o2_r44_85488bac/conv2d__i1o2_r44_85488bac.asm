{% set ib = (in0_d1 + 127) // 128 %}
{% set pack = 128 // out0_d2 %}
{% macro addimm(reg, n) %}{% for i in range((n + 126) // 127) %}INC {{reg}} {{ [127, n - i * 127] | min }} ;; {% endfor %}{% endmacro %}
{% macro tap(y,x) %}
 SET LR11 LR8 ;; {% if y %}INC LR11 {{y}} ;;{% endif %} BLT.S LR11 CR0 skip_{{y}}_{{x}} ;;
 BGE.S LR11 {{cr.input_hw}}.H skip_{{y}}_{{x}} ;;
 SET LR11 LR9 ;; {% if x %}INC LR11 {{x}} ;;{% endif %} BLT.S LR11 CR0 skip_{{y}}_{{x}} ;;
 BGE.S LR11 {{cr.input_hw}}.L skip_{{y}}_{{x}} ;;
 SET LR12 LR6 ;; {{addimm('LR12', (y * in0_d3 + x) * ib)}}
 {% for b in range(ib) %}
 LD.MULT R0 LR12 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR14 ; INC LR12 1 ;;
 INC LR5 1 ;;
 MULT.RC.VV LR14 R0 0 LR14 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR10 {{cr.full}}.L ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR14 ;;
 INC LR5 1 ;;
 MULT.RC.VV LR14 R0 0 LR14 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR10 {{cr.full}}.L ;;
 {% endfor %}
 B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
 ADD LR5 LR5 {{cr.plane}} ;; ADD LR5 LR5 {{cr.plane}} ;;
end_{{y}}_{{x}}:
{% endmacro %}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;; SET LR14 CR0 ;;
out_channel:
 SET LR1 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
 {% if padding %}DEC LR7 {{padding * (in0_d3 + 1) * ib}} ; DEC LR9 {{padding}} ;;{% endif %}
out_row:
 LD.MULT R0 LR4 {{cr.weights}} ;;
 MULT.EE LR14 CR0 0 LR14 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
 SET LR10 CR0 ; SET LR15 CR0 ;;
column:
 SET LR2 CR0 ; SET LR8 CR0 ; SET LR6 LR7 ;;
 {% if padding %}DEC LR8 {{padding}} ;;{% endif %}
pixel:
 SET LR5 LR4 ;; LD.MULT R0 LR5 {{cr.weights}} ;; INC LR5 1 ;;
 MULT.EE LR14 CR1 0 LR14 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR10 {{cr.one}}.L ;;
 {% for y in range(kh) %}{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}{% endfor %}
 INC LR10 1 ; INC LR2 1 ; INC LR8 {{stride}} ;;
 {{addimm('LR6', stride * in0_d3 * ib)}}
 SET LR11 CR0 ;; {{addimm('LR11', out0_d2)}} BLT.S LR2 LR11 pixel ;;
 INC LR1 1 ; INC LR15 1 ; INC LR9 {{stride}} ;;
 {{addimm('LR7', stride * ib)}}
 SET LR11 CR0 ;; {{addimm('LR11', out0_d3)}} BGE.S LR1 LR11 store ;;
 SET LR11 CR0 ;; {{addimm('LR11', pack)}} BLT.S LR15 LR11 column ;;
store:
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
 INC LR3 1 ;;
 SET LR11 CR0 ;; {{addimm('LR11', out0_d3)}} BLT.S LR1 LR11 out_row ;;
 INC LR0 1 ;; {{addimm('LR4', 1 + 2 * kh * kw * ib)}}
 SET LR11 CR0 ;; {{addimm('LR11', out0_d1)}} BLT.S LR0 LR11 out_channel ;;
 HALT ;;
