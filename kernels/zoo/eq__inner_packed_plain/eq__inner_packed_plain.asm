{# Each comparison direction must be clamped separately before combining. #}
{% set chunks = (in0_d2 + 127) // 128 %}
{% set tail = (in0_d2 - 1) % 128 + 1 %}
{% macro num(reg, n) %}
    SET {{ reg }} CR0 ;;
{% for shift in [28,21,14,7,0] %}
{% if n >= 2 ** (shift + 7) %}
{% for bit in range(7) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if (n // (2 ** shift)) % 128 %}
    INC {{ reg }} {{ (n // (2 ** shift)) % 128 }} ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR3 CR0 ;;
    SET LR5 CR1 ;;
    INC LR5 1 ;;
    MULT.VE LR0 CR0 0 LR5 {{ cr.inf_mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR5 ;;
    LD.MULT R0 LR5 {{ cr.gate }} ;;
    INC LR5 1 ; MULT.EE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR5 ;;
    {{ num('LR15', in0_d0 * in0_d1) }}
row:
    {{ num('LR13', chunks) }}
chunk:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 {{ cr.pregain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    ADD LR4 LR2 CR1 ;;
    {{ num('LR5', 128) }}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR5 ;;
    MULT.RC.VE LR3 {{ cr.pregain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.inf_mask }}.H {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    SET LR5 CR1 ; MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.inf_mask }}.H ; ACC.ADD.FIRST ;;
    INC LR5 2 ; LD.MULT R0 LR5 {{ cr.gate }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    ADD LR4 LR2 CR1 ;;
    {{ num('LR5', 128) }}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR5 ;;
    MULT.RC.VE LR3 {{ cr.pregain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    SET LR8 CR1 ; MULT.VE LR0 {{ cr.pregain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.inf_mask }}.H {{ cr.gate }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.gate }} ;;
    SET LR5 CR1 ; MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.inf_mask }}.H ; ACC.ADD.FIRST ;;
    INC LR5 2 ; LD.MULT R0 LR5 {{ cr.gate }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR8 ;;
    SET LR5 CR1 ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    INC LR5 2 ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; LD.MULT R0 LR5 {{ cr.gate }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% if tail != 128 %}
    BEQ LR13 CR1 store_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE relu {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% if tail != 128 %}
    BEQ CR0 CR0 stored ;;
store_tail:
    ACTIVATE.QUANTIZE relu {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
stored:
{% endif %}
    INC LR1 1 ; INC LR2 1 ; DEC LR13 1 ;;
    BNE LR13 CR0 chunk ;;
{% if tail != 128 %}
    INC LR3 {{ tail }} ;;
    {{ num('LR4', 128) }}
    BLT.S LR3 LR4 no_carry ;;
    SUB LR3 LR3 LR4 ; B carry_done ;;
no_carry:
    DEC LR2 1 ;;
carry_done:
{% endif %}
    DEC LR15 1 ;;
    BNE LR15 CR0 row ;;
    HALT ;;
