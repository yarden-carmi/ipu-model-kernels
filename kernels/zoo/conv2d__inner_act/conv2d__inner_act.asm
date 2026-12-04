{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro add(r,n) %}
{% for k in range(0,n|abs,255) %}{{ 'INC' if n > 0 else 'DEC' }} {{r}} {{ [255,n|abs-k]|min }} ;;{% endfor %}
{% endmacro %}
{% macro bias() %}
 LD.MULT.CYCLIC LR3 {{cr.weights}} LR0 ; SET LR13 LR3 ;;
 INC LR13 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ;;
{% endmacro %}
 SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
 SET LR1 CR0 ;;
channel:
 {{bias()}}
 SET LR8 CR0 ; SET LR9 CR0 ;;
row:
 SET LR10 CR0 ; SET LR6 LR3 ;;
 INC LR6 2 ;;
pixel:
 ADD LR11 LR9 LR9 ;;
 DEC LR11 1 ;;
 {% for ky in range(3) %}
 {% if ky %}INC LR11 1 ;;{% endif %}
 BLT.S LR11 CR0 skip_{{ky}} ;;
 BGE.S LR11 {{cr.in0_d2}} skip_{{ky}} ;;
 ADD LR12 LR4 LR11 ; LD.MULT R0 LR12 {{cr.in0}} ; SET LR13 LR6 ;;
 {{add('LR13',ky*2)}}
 LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
 INC LR13 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR8 {{ds}} ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR8 {{ds}} ;;
 skip_{{ky}}:
 {% endfor %}
 INC LR8 1 ; INC LR10 1 ; INC LR6 6 ;;
 SET LR15 CR0 ;;
 {{add('LR15',128)}}
 BLT.S LR8 LR15 not_full ;;
 ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
 INC LR5 1 ;;
 {{bias()}}
 SET LR8 CR0 ;;
not_full:
 BLT.S LR10 {{cr.out0_d3}} pixel ;;
 INC LR9 1 ;;
 BLT.S LR9 {{cr.out0_d2}} row ;;
 {% if (out0_d2*out0_d3)%128 %}
 ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
 INC LR5 1 ;;
 {% endif %}
 SET LR13 {{cr.weight_rows}} ;;
 DEC LR13 1 ;;
 LD.MULT R0 LR13 {{cr.weights}} ;;
 {% for i in range(2) %}
 MULT.VE LR0 CR0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.one}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
 INC LR5 1 ;;
 {% endfor %}
 {{add('LR3',2+6*out0_d3)}}
 {{add('LR4',in0_d2)}}
 INC LR1 1 ; SET LR14 CR0 ;;
 {{add('LR14',cout)}}
 BLT.S LR1 LR14 channel ;;
 HALT ;;
