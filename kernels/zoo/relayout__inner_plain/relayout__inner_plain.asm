{% macro number(reg, value) %}
 SET {{reg}} CR0 ;;
 {% for bit in range(value.bit_length() - 1, -1, -1) %}
 {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
 {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ;; DEC LR3 1 ;;
 {{number('LR12', in0_d2)}}
 {{number('LR13', in0_d3 - 1)}}
 {% if in0_d2 >= 128 and in0_d2 % 128 %}
 {{number('LR14', in0_d2 // 128)}}
 {% endif %}
plane:
 SET LR4 CR0 ;;
channel:
 SET LR5 CR0 ; SET LR6 LR1 ; SET LR7 CR0 ;;
chunk:
 SET LR7 CR0 ; SET LR8 LR6 ;;
 DEC LR7 1 ; LD.MULT R0 LR8 {{cr.in0}} ;;
 {% if in0_d2 >= 128 %}
 {% if in0_d2 % 128 %} 
 BGE.S LR5 LR14 tail ;;
 {% endif %}
gather:
 MULT.EE LR4 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.ds_pair}}.H ; INC LR8 1 ; LD.MULT R0 LR8 {{cr.in0}} ; INC LR7 1 ; BLT.S LR7 {{cr.full_bound}} gather ;;
 MULT.EE LR4 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.ds_pair}}.H ; INC LR7 1 ; INC LR3 1 ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
 {% if in0_d2 % 128 %} B stored ;; {% endif %}
 {% endif %}
 {% if in0_d2 % 128 %}
tail:
 {% if in0_d2 % 128 > 1 %}
 MULT.EE LR4 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.ds_pair}}.H ; INC LR8 1 ; LD.MULT R0 LR8 {{cr.in0}} ; INC LR7 1 ; BLT.S LR7 {{cr.tail_bound}} tail ;;
 {% endif %}
 MULT.EE LR4 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.ds_pair}}.H ; INC LR7 1 ; INC LR3 1 ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
stored:
 {% endif %}
 INC LR6 128 ; INC LR5 1 ; BLT.S LR5 {{cr.full_chunks}} chunk ;;
 INC LR4 1 ; BLT.S LR4 LR13 channel ;;
 ADD LR1 LR1 LR12 ; INC LR2 1 ; BLT.S LR2 {{cr.full_groups}} plane ;;
 HALT ;;
