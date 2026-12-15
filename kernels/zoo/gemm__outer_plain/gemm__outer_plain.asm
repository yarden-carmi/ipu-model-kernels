{# Each dot reduces the channel lanes into a spatial output lane. #}
{% set chunks = (k + 127) // 128 %}
{% set slots = 1 if out0_d2 > 64 else 2 %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR13 CR0 ; SET LR1 CR0 ;;
    INC LR1 128 ;;
    INC LR13 {{ in0_d0 }} ;;
    DEC LR7 1 ; DEC LR9 1 ;;
batch:
    SET LR10 CR0 ; SET LR14 CR0 ; SET LR5 {{ cr.out0_d1 }} ;;
    DEC LR10 1 ; DEC LR14 1 ;;
channel:
    SET LR11 CR0 ; SET LR6 CR0 ; LD.MULT R1 LR14 {{ cr.b }} ; INC LR14 1 ;;
    INC LR6 {{ (out0_d3 + slots - 1) // slots }} ;;
xgroup:
{% for s in range(slots) %}
    SET LR2 CR0 ; SET LR12 CR0 ; SET LR3 LR8 ;;
{% if s %}    INC LR2 {{ out0_d2 }} ; INC LR3 {{ chunks }} ;;{% endif %}
    ADD LR3 LR3 LR11 ;;
    SET LR12 {{ cr.out0_d2 }} ;;
yloop{{ s }}:
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.full }}.L ; SET LR4 LR10 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% for c in range(chunks) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L{% if not loop.last %} ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
    INC LR2 1 ; DEC LR12 1 ; INC LR3 {{ (out0_d3 - 1) * chunks + 1 }} ; BNE LR12 CR1 yloop{{ s }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR11 {{ slots * chunks }} ; DEC LR6 1 ; BNE LR6 CR1 xgroup ;;
    INC LR10 {{ 2 * chunks }} ; DEC LR5 1 ; BNE LR5 CR1 channel ;;
    ADD LR8 LR8 {{ cr.batchstep }} ; DEC LR13 1 ; BNE LR13 CR1 batch ;;
    HALT ;;
