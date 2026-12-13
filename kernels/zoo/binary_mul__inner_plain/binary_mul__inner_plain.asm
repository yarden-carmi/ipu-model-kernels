{% macro affine(mask, next, last) %}
 MULT.RC.VV LR0 R0 0 LR0 {{mask}} {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
 MULT.RC.VV LR1 R0 0 LR0 {{mask}} {{cr.qf_in0}}.L ; ACC.ADD ;;
 MULT.RC.VE LR2 CR1 0 LR0 {{mask}} {{cr.qf_c1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}} {{cr.qf_out0}}.L {{cr.out0}} LR4 ; INC LR4 1 {% if next %}; LD.MULT R0 LR8 {{cr.in0}}{% endif %}{% if last %}; INC LR7 1 ; BLT.S LR7 {{cr.height}} row{% endif %} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 INC LR1 128 ; INC LR2 128 ; SET LR8 CR0 ;;
 INC LR2 128 ; DEC LR4 1 ; SET LR9 {{cr.channel_last}} ;;
channel:
 LD.MULT.CYCLIC LR6 {{cr.c0}} LR0 ; SET LR7 CR0 ;;
 LD.MULT.CYCLIC LR6 {{cr.c2}} LR1 ;;
 LD.MULT.CYCLIC LR6 {{cr.c1}} LR2 ;;
row:
 LD.MULT R0 LR8 {{cr.in0}} ;;
{% for i in range((in0_d3 + 127) // 128) %}
 {{affine(cr.active ~ '.L' if loop.last else 'CR15.L', not loop.last, loop.last)}}
{% endfor %}
 INC LR5 1 ; INC LR6 1 ; BLT.S LR6 LR9 channel ;;
 SET LR6 CR0 ; BLT.S LR5 {{cr.channels}} channel ;;
 HALT ;;
