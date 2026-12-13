    # The upstream lane order requires a transpose into output rows.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR10 128 ; INC LR11 128 ;;
plane:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
row:
    SET LR9 CR0 ;;
chunk:
    ADD LR6 LR2 LR4 ; SET LR7 CR0 ; SET LR5 CR0 ;;
{% if in0_d3 <= 128 and in0_d3 % 32 == 0 %}
    DEC LR7 1 ;;
gather_block:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% for i in range(32) %}
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; ADD LR6 LR6 {{ cr.segments }} ; INC LR7 1 {% if not loop.last %}; LD.MULT R0 LR6 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
    INC LR9 32 ;;
    BLT.S LR9 {{ cr.width }} gather_block ;;
{% else %}
gather:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; ADD LR6 LR6 {{ cr.segments }} ; INC LR5 1 ;;
    INC LR9 1 ; INC LR7 1 ;;
    BEQ LR9 {{ cr.width }} gathered ;;
    BLT.S LR5 LR10 gather ;;
{% endif %}
gathered:
    LD.MULT R1 LR1 {{ cr.operand }} ;;
    BEQ LR9 {{ cr.width }} last_chunk ;;
    MULT.VE LR11 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B chunk ;;
last_chunk:
    MULT.VE LR11 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_out }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    INC LR8 1 ; INC.MODP2 LR3 CR1 7 ;;
    BNZ LR3 same_chunk ;;
    INC LR4 1 ;;
same_chunk:
    BLT.S LR8 {{ cr.height }} row ;;
    ADD LR2 LR2 {{ cr.plane }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.planes }} plane ;;
    HALT ;;
