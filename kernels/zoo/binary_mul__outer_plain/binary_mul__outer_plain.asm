    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if plane <= 32 %}
    SUB LR2 LR2 CR1 ;;
{% endif %}
{% for b in range(in0_d0 * ((in0_d1 + 127) // 128)) %}
    LD.MULT R0 LR0 {{ cr.in1 }} ; SET LR3 CR0 ; SET LR7 CR0 ;;
    INC LR0 1 ; INC LR7 {{ [128, in0_d1 - (b % ((in0_d1 + 127) // 128)) * 128] | min }} ;;
{% if plane <= 32 %}
    DEC LR7 1 ;;
{% endif %}
channel_{{ b }}:
{% if plane <= 32 %}
    SET LR4 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR4 ;;
{% for r in range(plane) %}
    MULT.RC.VE LR4 LR3 0 LR4 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.{{ 'H' if r == plane - 1 else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {% if r < plane - 1 %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR4{% endif %} ; INC LR1 1 ; INC LR2 1 ;;
{% endfor %}
    INC LR3 1 ; BLT.S LR3 LR7 channel_{{ b }} ;;
{% else %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
row_{{ b }}:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR4 ;;
{% if in0_d2 % pack != 0 %}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.limit }} full_{{ b }} ;;
    MULT.RC.VE LR4 LR3 0 LR4 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR1 1 ; INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 LR7 channel_{{ b }} ;;
    BEQ CR0 CR0 end_{{ b }} ;;
full_{{ b }}:
{% endif %}
    MULT.RC.VE LR4 LR3 0 LR4 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% if in0_d2 % pack == 0 %}
    INC LR5 1 ;;
{% endif %}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR5 {{ cr.limit }} row_{{ b }} ;;
    INC LR3 1 ;;
    BLT.S LR3 LR7 channel_{{ b }} ;;
{% endif %}
end_{{ b }}:
{% endfor %}
    HALT ;;
