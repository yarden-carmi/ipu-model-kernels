{% macro mac(lane) %}MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR10 {{ cr.rows }} ;;
    SET LR5 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ; SET LR11 CR0 ;;
tile:
    SET LR2 LR8 ; SET LR3 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for j in range((s0_k + 127) // 128) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR2 1 ; DEC LR3 1 ;;
{% set count = [128, s0_k - 128 * j] | min %}
{% if count > 1 %}
loop_{{ j }}:
    {{ mac('LR3') }} ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR3 {{ cr.full_end if count == 128 else cr.loop_end }} loop_{{ j }} ;;
{% endif %}
    {{ mac('LR3') }} ; INC LR3 1 ; INC LR4 1 ;;
{% endfor %}
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR11 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% if s0_n % 128 %}
    BEQ LR6 CR1 tail_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; B stored ;;
tail_store:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% if s0_n % 128 %}stored:{% endif %}
    INC LR5 1 ; INC LR11 1 ; DEC LR6 1 ;;
    BNE LR6 CR0 tile ;;
    INC LR8 {{ (s0_k + 127) // 128 }} ;;
    DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
