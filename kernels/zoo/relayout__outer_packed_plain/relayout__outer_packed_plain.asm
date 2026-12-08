{% if in0_d0 == 2 %}
{% macro half(odd, last) %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% if last %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 {{ 'on_inv' if odd else 'on' }} off LR0 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 {{ 'on_inv' if odd else 'on' }} off LR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 {{ 'on_inv' if odd else 'on' }} off LR6 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR1 ;;
    DEC LR1 1 ;;
    INC LR6 1 ;;
{% for b in range(2) %}
    SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ;;
outer{{ b }}:
{% if in0_d1 // 128 > 0 %}
    SET LR7 CR0 ;;
chunk{{ b }}:
    {{ half(b == 1, false) }}
    INC LR7 1 ; BLT.S LR7 LR8 chunk{{ b }} ;;
{% endif %}
{% if in0_d1 % 128 > 0 %}
{% if in0_d1 % 128 <= 64 %}
    {{ half(b == 1, true) }}
{% else %}
    {{ half(b == 1, false) }}
{% endif %}
{% endif %}
    INC LR3 1 ; BLT.S LR3 LR9 outer{{ b }} ;;
{% endfor %}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.copy_tail if in0_d1 < 64 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.last }} loop ;;
    HALT ;;
{% endif %}
