{% macro scalar(c, q, acc, ra='LR0') %}MULT.VE {{ ra }} {{ c }} 0 LR0 {{ cr.full }}.L {{ q }}.L ; {{ acc }}{% endmacro %}
{% macro store(fn, q, offset) %}ACTIVATE.QUANTIZE {{ fn }} {{ cr.full }}.L {{ q }}.L {{ cr.recip }} {{ offset }}{% endmacro %}
{% set b = cr.qf_in1 %}
{% set q = cr.qf_in0 %}
{% set g = cr.qf_out0 %}
    DEC LR15 1 ; INC LR3 128 ;;
    INC LR4 128 ;;
    INC LR4 128 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR15 ; INC LR15 1 ;;
{% endfor %}
{% for i in range(1,8) %}
    INC LR{{ 4+i }} {{ i }} ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    {{ scalar('CR0', b, 'ACC.ADD.FIRST') }} ;;
    {{ scalar('CR0', b, 'ACC.SUB') }} ; {{ store(act_s0,q,'LR7') }} ;;
    LD.MULT R0 LR7 {{ cr.recip }} ;;
    {{ scalar(cr.scale_down,q,'ACC.ADD.FIRST') }} ; {{ store('identity',q,'LR7') }} ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    {{ scalar('CR1',b,'ACC.ADD.FIRST') }} ; {{ store(act_s0,q,'LR0') }} ;;
    {{ scalar(cr.scale_up,b,'ACC.SUB.FIRST') }} ; {{ store('relu6',q,'LR6') }} ;;
    {{ scalar(cr.scale_up,b,'ACC.ADD.FIRST') }} ; {{ store('relu6',q,'LR5') }} ;;
    LD.MULT R0 LR5 {{ cr.recip }} ;;
    LD.MULT R0 LR6 {{ cr.recip }} ; {{ scalar('CR1',q,'ACC.ADD.FIRST') }} ;;
    LD.MULT R0 LR7 {{ cr.recip }} ; {{ scalar('CR1',q,'ACC.ADD') }} ; {{ store('identity',q,'LR5') }} ;;
    LD.MULT R0 LR5 {{ cr.recip }} ; {{ scalar('CR1',q,'ACC.ADD.FIRST') }} ;;
    LD.MULT R0 LR7 {{ cr.recip }} ; {{ scalar('CR1',q,'ACC.SUB') }} ; {{ store('relu',q,'LR6') }} ;;
    LD.MULT R0 LR6 {{ cr.recip }} ; {{ scalar('CR1',q,'ACC.ADD.FIRST') }} ;;
    {{ scalar('CR1',q,'ACC.ADD') }} ; {{ store('identity',q,'LR6') }} ;;
    LD.MULT R0 LR6 {{ cr.recip }} ;;
    LD.MULT R0 LR7 {{ cr.recip }} ; {{ scalar(cr.two,q,'ACC.ADD.FIRST') }} ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ; {{ scalar(cr.two,q,'ACC.SUB') }} ;;
    LD.MULT R0 LR0 {{ cr.recip }} ; {{ scalar(cr.two,b,'ACC.ADD') }} ; {{ store(act_s0,q,'LR10') }} ;;
    # Refine the stored reciprocal with one Newton correction. Keep the
    # correction in its own row so it does not round back to the seed grid.
    LD.MULT.CYCLIC LR10 {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.recip }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; {{ scalar('CR1',q,'ACC.ADD.FIRST') }} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ q }}.L ; ACC.SUB ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ q }}.L ; ACC.SUB ; {{ store('identity',q,'LR11') }} ;;
    LD.MULT R1 LR11 {{ cr.recip }} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ q }}.L ; ACC.ADD.FIRST ; {{ store('identity',q,'LR11') }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.recip }} LR4 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    LD.MULT R1 LR5 {{ cr.recip }} ; {{ scalar('CR1',q,'ACC.ADD.FIRST') }} ;;
    {{ scalar(cr.scale_up,q,'ACC.SUB','LR3') }} ; {{ store('relu',q,'LR8') }} ;;
    {{ scalar('CR1',q,'ACC.SUB.FIRST') }} ;;
    {{ scalar(cr.scale_up,q,'ACC.SUB','LR3') }} ; {{ store('relu',q,'LR9') }} ;;
    LD.MULT R0 LR8 {{ cr.recip }} ;;
    LD.MULT R0 LR9 {{ cr.recip }} ; {{ scalar(cr.gain_scale,q,'ACC.ADD.FIRST') }} ;;
    {{ scalar(cr.gain_scale,q,'ACC.SUB') }} ; {{ store('identity',g,'LR9') }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.recip }} LR3 ; SET LR12 LR1 ; ADD LR13 LR1 LR14 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ; SUB LR2 LR1 {{ cr.chunks }} ; SET LR15 LR1 ;;
    BEQ LR12 LR13 last_row ; ADD LR12 LR12 {{ cr.chunks }} ;;
{% macro divide_row(next_row) %}
    {{ scalar(cr.scale_up,q,'ACC.ADD.FIRST') }} ; ADD LR2 LR2 {{ cr.chunks }} ; ADD LR15 LR15 {{ cr.chunks }} ;;
    {{ scalar(cr.scale_up,q,'ACC.ADD') }} ; {{ store('relu6',g,'LR11') }} ;;
    LD.MULT R1 LR11 {{ cr.recip }} ; {{ scalar(cr.scale_up,q,'ACC.SUB.FIRST') }} ;;
    {{ scalar(cr.scale_up,q,'ACC.SUB') }} ; {{ store('relu6',g,'LR8') }} ;;
    LD.MULT R1 LR8 {{ cr.recip }} ; MULT.RC.VV LR3 R1 0 LR0 {{ cr.full }}.L {{ g }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR3 R1 0 LR0 {{ cr.full }}.L {{ g }}.L ; ACC.SUB ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ q }}.L ; ACC.ADD ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ q }}.L ; ACC.ADD ;;
    MULT.RC.VV LR4 R0 0 LR0 {{ cr.full }}.L {{ q }}.L ; ACC.ADD ;;
    MULT.RC.VV LR4 R0 0 LR0 {{ cr.full }}.L {{ q }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {% if next_row %}; LD.MULT R0 LR15 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.chunks }} ; BLT.S LR12 LR13 row {% endif %};;
{% endmacro %}
row:
    {{ divide_row(true) }}
last_row:
    {{ divide_row(false) }}
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.chunks }} chunk ;;
    HALT ;;
