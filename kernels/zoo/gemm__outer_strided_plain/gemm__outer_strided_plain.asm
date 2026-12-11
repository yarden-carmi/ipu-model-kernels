{% macro step(ptr, lane, loop=false) %}
    LD.MULT R0 {{ ptr }} {{ cr.in0 }} ;;
    ADD {{ ptr }} {{ ptr }} {{ cr.pitch }} ;;
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD {{ ptr }} {{ ptr }} {{ cr.pitch }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if loop %} ; DEC LR10 1 ; BNE LR10 CR1 pair{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR15 LR1 ; DEC LR5 1 ;;
batch:
    SET LR14 {{ cr.rows }} ; SET LR13 CR0 ; SET LR12 CR0 ;;
    SET LR8 LR6 ;;
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    SET LR2 LR8 ; SET LR11 LR13 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% if k <= 32 and in0_d1 % in0_d2 == 0 and 128 % (in0_d1 // in0_d2) == 0 %}
    DEC LR11 {{ in0_d1 // in0_d2 }} ;;
{% for i in range(k) %}
{% if i > 0 and i % (128 // (in0_d1 // in0_d2)) == 0 %}
    DEC LR11 128 ; INC LR2 1 ;;
{% endif %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR11 {{ in0_d1 // in0_d2 }} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% endfor %}
{% else %}
    SET LR10 CR0 ;;
    INC LR10 {{ k }} ;;
dot:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    INC LR11 16 ; DEC LR10 1 ;;
    BLT.S LR11 LR7 no_k_wrap ;;
    DEC LR11 128 ; INC LR2 1 ;;
no_k_wrap:
    BNE LR10 CR0 dot ;;
{% endif %}
    DEC LR4 1 ; DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR5 ; INC LR5 1 ; DEC LR14 1 ; BEQ LR14 CR1 next_batch ;;
    INC LR12 1 ; ADD LR8 LR8 {{ cr.pitch }} ;;
    SET LR3 CR0 ;;
    INC LR3 32 ;;
    BLT.S LR12 LR3 row ;;
    SET LR12 CR0 ; SET LR8 LR6 ; INC LR13 1 ; B row ;;
next_batch:
    ADD LR6 LR6 {{ cr.batchstep }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
{% if in0_d0 == 2 and in0_d1 % 64 == 0 %}
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR5 1 ; DEC LR7 1 ; SET LR9 CR0 ;;
    INC LR9 {{ n }} ; SET LR11 CR0 ; SET LR2 CR0 ;;
{% set batchsize = in0_d1 * ((n + 127) // 128) %}
{% for i in range((batchsize + 254) // 255) %}
    INC LR11 {{ [255, batchsize - i * 255] | min }} ;;
{% endfor %}
    INC LR2 127 ;;
channel:
    INC LR5 1 ; SET LR8 CR0 ; SET LR13 LR6 ;;
    INC LR8 {{ in0_d1 // 64 }} ;;
group:
    SET LR12 LR13 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    DEC LR4 1 ; INC LR10 64 ;;
position:
    LD.MULT R0 LR12 {{ cr.tmp }} ; ADD LR3 LR12 LR11 ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.scalar }}.L ; INC LR4 1 ; LD.MULT R0 LR3 {{ cr.tmp }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.scalar }}.L ; INC LR4 1 ; ADD LR12 LR12 {{ cr.tiles }} ; DEC LR10 1 ; BNE LR10 CR1 position ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; SET LR13 LR12 ; DEC LR8 1 ; BNE LR8 CR1 group ;;
    DEC LR9 1 ; BEQ LR9 CR1 finished ;;
    BLT.S LR5 LR2 channel ;;
    SET LR5 CR0 ; DEC LR5 1 ; INC LR6 1 ; B channel ;;
finished:
    HALT ;;
{% else %}
    HALT ;;
{% endif %}
