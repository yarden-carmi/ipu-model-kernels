{% set chunks = (out0_d1 + 127) // 128 %}
    DEC LR2 1 ; DEC LR9 {{ chunks + 1 }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
row:
{% for i in range(chunks) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail if i == chunks - 1 else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if i == chunks - 1 %}; BLT.S LR1 LR9 row {% endif %} ;;
{% endfor %}
{% for i in range(chunks) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail if i == chunks - 1 else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if i < chunks - 1 %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %} ;;
{% endfor %}
    HALT ;;
