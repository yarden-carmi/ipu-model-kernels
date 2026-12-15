{# GEMM with m = 1: per head h (128 output channels on the lanes), copy the 511 in1 rows,
   then accumulate in0 (one row of k = 768, six chunks of 128) through the folded weight rows
   and store the result as row 511 of that head.
   Timing: a word's LR writes land before its LD and MULT read them; only a branch sees the value from before. #}
{% macro number(reg, value) %}
 SET {{reg}} CR0 ;;
 {% for bit in range(value.bit_length() - 1, -1, -1) %}
 {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
 {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
 SET LR7 CR0 ; SET LR9 {{cr.tiles}} ;;
head:
 {{number('LR13', 511)}}
copy:
 LD.MULT R0 LR15 {{cr.in1}} ;;
 MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
 INC LR5 1 ; INC LR15 1 ; DEC LR13 1 ;;
 BNE LR13 CR0 copy ;;
 SET LR8 LR7 ; SET LR10 CR0 ;;
 LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ;;
{% for chunk in range((k + 127) // 128) %}
 LD.MULT R0 LR10 {{cr.in0}} ; SET LR11 CR0 ;;
 MULT.RC.VE LR0 LR11 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD{% if chunk == 0 %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ; INC LR8 1 ; INC LR10 1 ;;
 {{number('LR12', 126)}}
lane_{{chunk}}:
 MULT.RC.VE LR0 LR11 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ; INC LR8 1 ; INC LR11 1 ; DEC LR12 1 ; BNE LR12 CR0 lane_{{chunk}} ;;
{% endfor %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
 INC LR5 1 ;;
 {{number('LR4', 768)}}
 ADD LR7 LR7 LR4 ; DEC LR9 1 ;;
 BNE LR9 CR0 head ;;
 HALT ;;
