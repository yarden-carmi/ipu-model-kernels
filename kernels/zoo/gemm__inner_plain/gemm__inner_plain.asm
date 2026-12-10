{% macro channel(label) %}
 SET LR1 LR9 ; SET LR6 {{cr.msize}} ; SET LR5 CR0 ;;
 {{ label }}_row:
 LD.MULT R0 LR4 {{cr.b}} ; SET LR2 LR3 ; SET LR7 {{cr.width}} ;;
 MULT.EE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR10 {{cr.one}}.L ;;
 INC LR4 1 ;; LD.MULT R0 LR4 {{cr.b}} ;;
 MULT.EE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR10 {{cr.one}}.L ; INC LR4 1 ;;
 LD.MULT R0 LR4 {{cr.b}} ;;
 MULT.EE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR10 {{cr.one}}.L ; DEC LR4 1 ;;
 DEC LR4 1 ;;
 {{ label }}_k:
 LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
 LD.MULT R0 LR2 {{cr.w}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR10 {{cr.full}}.L ; INC LR2 1 ;;
 LD.MULT R0 LR2 {{cr.w}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR10 {{cr.full}}.L ; INC LR2 1 ;;
 LD.MULT R0 LR2 {{cr.w}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR10 {{cr.full}}.L ; INC LR1 1 ; INC LR2 1 ; DEC LR7 1 ; BNE LR7 CR1 {{label}}_k ;;
 INC LR10 1 ; DEC LR6 1 ;;
 BLT.S LR10 LR14 {{label}}_no_store ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ; SET LR10 CR0 ;; INC LR8 1 ;;
 {{label}}_no_store:
 BNE LR6 CR0 {{label}}_row ;;
 ADD LR3 LR3 {{cr.width}} ; INC LR4 1 ;;
 ADD LR3 LR3 {{cr.width}} ; INC LR4 2 ;;
 ADD LR3 LR3 {{cr.width}} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
 SET LR12 CR0 ; SET LR14 CR0 ;; INC LR14 128 ;;
 {% for i in range((in0_d0 + 254)//255) %} INC LR12 {{ [255, in0_d0-i*255] | min }} ;; {% endfor %}
batch:
 SET LR3 CR0 ; SET LR4 CR0 ; SET LR11 {{cr.pairs}} ;;
pair:
 SET LR10 CR0 ;;
 {{channel('first')}}
 {% if n % 2 %}
 BEQ LR11 CR1 last_pair ;;
 {% endif %}
 {{channel('second')}}
 {% if (2 * in0_d1) % 128 %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.pairtail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;; INC LR8 1 ;;
 {% endif %}
 DEC LR11 1 ; BNE LR11 CR1 pair ;; B batch_done ;;
 {% if n % 2 %}
last_pair:
 {% if in0_d1 % 128 %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.singletail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR8 ;; INC LR8 1 ;;
 {% endif %}
 {% for i in range(( ((2 * in0_d1 + 127)//128) - ((in0_d1 + 127)//128) + 254)//255) %}
 INC LR8 {{ [255, ((2 * in0_d1 + 127)//128) - ((in0_d1 + 127)//128) - i*255] | min }} ;;
 {% endfor %}
 {% endif %}
batch_done:
 ADD LR9 LR9 {{cr.batch_stride}} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
 HALT ;;
