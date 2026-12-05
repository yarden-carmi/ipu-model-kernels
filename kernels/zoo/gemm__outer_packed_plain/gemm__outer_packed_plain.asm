{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 {{ cr.n }} ;;
feature:
    SET LR11 {{ cr.pitch }} ; SET LR12 CR0 ;;
tile:
{% if in0_d1 < 64 and in0_d0 == 4 and in0_d1 * in0_d0 <= 128 %}
    BNE LR12 CR0 second_store ;;
{% endif %}
    LD.MULT.CYCLIC LR7 {{ cr.b }} LR0 ; SET LR4 LR12 ; SET LR5 LR8 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% for j in range(chunks) %}
{% set count = [128, k - 128*j] | min %}
    LD.MULT R0 LR5 {{ cr.w }} ; SET LR3 CR0 ;;
    INC LR5 1 ; DEC LR3 1 ;;
{% if count > 1 %}
    SET LR6 CR0 ;;
    {% if count > 2 %}INC LR6 {{ count - 3 }}{% else %}DEC LR6 1{% endif %} ;;
chunk_{{ j }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR3 1 ; BLT.S LR3 LR6 chunk_{{ j }} ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if not loop.last %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }}{% endif %} ;;
{% endfor %}
{% if in0_d1 < 64 and in0_d0 == 4 %}
    BNE LR12 CR0 second_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail0 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; B stored ;;
second_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail1 }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
stored:
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
{% endif %}
    INC LR7 1 ; INC LR12 1 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    SET LR8 LR5 ; DEC LR10 1 ; BNE LR10 CR1 feature ;;
    HALT ;;
