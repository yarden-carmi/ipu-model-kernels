{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR7 CR0 ; SET LR9 {{ cr.n }} ;;
    INC LR1 128 ;;
    ADD LR2 LR1 LR1 ;;
    ADD LR3 LR2 LR1 ;;
feature:
    LD.MULT R1 LR4 {{ cr.w }} ;;
    INC LR4 1 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ in0_d0 }} ;;
{% for j in range(chunks) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR{{ j }} ;;
    INC LR4 1 ;;
{% endfor %}
{% for tile in range((out0_d0 * 64 + 127) // 128) %}
{% set count = [128, [0, out0_d0 * out0_d1 - tile * 128] | max] | min %}
{% if count %}
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR6 CR0 ; SET LR8 CR0 ;;
    INC LR8 {{ count }} ;;
position_{{ tile }}:
{% for j in range(chunks) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.RC.VV LR{{ j }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR5 1 ;;
{% endfor %}
    INC LR11 1 ;;
    BLT.S LR11 LR12 same_position_{{ tile }} ;;
    SET LR11 CR0 ; INC LR10 {{ chunks }} ;;
    SET LR5 LR10 ;;
    B address_done_{{ tile }} ;;
same_position_{{ tile }}:
    INC LR5 {{ (in0_d1 - 1) * chunks }} ;;
address_done_{{ tile }}:
    INC LR6 1 ;;
    BLT.S LR6 LR8 position_{{ tile }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail0 if tile == 0 else cr.tail1) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail1 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
{% endif %}
    INC LR7 1 ;;
{% endfor %}
    DEC LR9 1 ;;
    BNE LR9 CR0 feature ;;
    HALT ;;
