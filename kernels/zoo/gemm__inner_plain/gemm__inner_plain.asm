{% set f = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 {{ cr.nm1 }} ;;
    INC LR9 128 ; DEC LR10 1 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR9 ;;
channel:
    SET LR1 CR0 ; SET LR12 {{ cr.groups }} ; SET LR7 LR2 ;;
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ;;
group:
    SET LR3 CR0 ;;
lane:
{% if (k + 127) // 128 <= 32 %}
    SET LR4 LR1 ; SET LR5 LR7 ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM.FIRST LR3 {{ f }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR5 1 ;;
    LD.MULT R1 LR5 {{ cr.w }} ;;
{% for i in range((k + 127) // 128) %}
{% if not loop.last %}
    MULT.RC.VV LR0 R1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR3 {{ f }} ; INC LR5 1 ; INC LR4 1 ; LD.MULT R1 LR5 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% else %}
    MULT.RC.VV LR0 R1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR3 {{ f }} ;;
{% endif %}
{% endfor %}
    ADD LR1 LR1 {{ cr.chunks }} ; INC LR3 1 ; BLT.S LR3 {{ cr.lastlane }} lane ;;
{% else %}
    MULT.RC.VV LR9 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM.FIRST LR3 {{ f }} ; SET LR4 LR1 ; SET LR5 LR7 ; SET LR6 {{ cr.chunks }} ;;
    INC LR5 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    LD.MULT R1 LR5 {{ cr.w }} ; INC LR4 1 ;;
chunk:
    MULT.RC.VV LR0 R1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR3 {{ f }} ; INC LR4 1 ; INC LR5 1 ; DEC LR6 1 ; BNE LR6 CR1 more ;;
    ADD LR1 LR1 {{ cr.chunks }} ; INC LR3 1 ; BLT.S LR3 {{ cr.lastlane }} lane ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR12 1 ; BNE LR12 CR1 group ;;
    ADD LR2 LR2 {{ cr.wrows }} ; DEC LR11 1 ; BNE LR11 CR1 channel ;;
    HALT ;;
{% if (k + 127) // 128 > 32 %}
more:
    DEC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    LD.MULT R1 LR5 {{ cr.w }} ; B chunk ;;
{% endif %}
