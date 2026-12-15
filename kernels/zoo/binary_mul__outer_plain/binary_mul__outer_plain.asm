{% set blocks = 2 * ((in0_d2 + 255) // 256) %}
{% set valid = (in0_d2 + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR1 128 ; INC LR2 128 ;;
    INC LR2 128 ; INC LR3 128 ; INC LR4 128 ;;
    INC LR3 128 ; INC LR4 128 ;;
    INC LR3 128 ; INC LR4 128 ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c4 }} LR4 ;;
pixel:
    {% for b in range(valid) %}
    {% set ds = cr.active ~ '.L' if b == valid - 1 and in0_d2 % 128 else 'CR15.L' %}
    {% if b %}INC LR7 1 ; {% endif %}LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ ds }} {{ cr.qf_c1 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR4 CR1 0 LR0 {{ ds }} {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    {% endfor %}
    {% for b in range(blocks - valid) %}
    MULT.EE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
    {% endfor %}
    INC LR7 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.d3 }} pixel ;;
    INC LR6 1 ; INC LR8 1 ;;
    {% if in0_d0 > 1 %}BLT.S LR6 {{ cr.d1 }} channel ;; SET LR6 CR0 ;;{% endif %}
    BLT.S LR8 {{ cr.channels }} channel ;;
    HALT ;;
