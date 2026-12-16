{# View order is pixel, channel, lane in storage. Gather each mean into its channel lane. #}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
 SET LR6 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
pixel:
 SET LR7 CR0 ; SET LR9 CR0 ;;
 DEC LR7 1 ;;
{% if out0_d1 <= 32 %}
{% for c in range(out0_d1) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.valid }}.L ; INC LR2 1 ; INC LR7 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endfor %}
{% else %}
channel:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.valid }}.L ; INC LR2 1 ; INC LR7 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR9 LR14 channel ;;
{% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastout }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
 INC LR8 1 ; INC LR6 1 ; BLT.S LR6 LR15 pixel ;;
 HALT ;;
