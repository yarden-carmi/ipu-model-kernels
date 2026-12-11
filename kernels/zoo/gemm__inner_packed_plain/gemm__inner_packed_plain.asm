{# Broadcast each spatial input onto a vector of output channels. #}
{% if n < 128 and 128 // n > 1 %}
{% set p = 128 // n %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR11 {{ cr.spatial }} ;;
    SET LR12 CR0 ; DEC LR5 1 ;;
    INC LR12 {{ out0_d3 }} ;;
packed_group:
    SET LR4 CR0 ; SET LR8 CR0 ;;
    INC LR8 {{ p }} ; DEC LR4 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
packed_pixel:
    SET LR3 LR2 ; SET LR9 {{ cr.k }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
packed_channel:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR3 LR3 {{ cr.pitch }} ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ; BNE LR9 CR1 packed_channel ;;
    INC LR1 1 ; DEC LR11 1 ; DEC LR12 1 ;;
    BLT.S LR1 {{ cr.packed_width }} packed_no_wrap ;;
    SET LR1 CR0 ; INC LR2 1 ;;
packed_no_wrap:
    DEC LR8 1 ; BEQ LR12 CR0 packed_store ;;
    BNE LR8 CR0 packed_pixel ;;
packed_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    BEQ LR11 CR0 packed_batch ;;
    BNE LR12 CR0 packed_group ;;
    SET LR12 CR0 ;;
    INC LR12 {{ out0_d3 }} ; B packed_group ;;
packed_batch:
    DEC LR10 1 ; BEQ LR10 CR1 packed_finish ;;
    SET LR11 {{ cr.spatial }} ; SET LR12 CR0 ; SET LR1 CR0 ;;
    INC LR12 {{ out0_d3 }} ;;
    ADD LR6 LR6 {{ cr.batch_stride }} ;;
    SET LR2 LR6 ; B packed_group ;;
packed_finish:
    HALT ;;
{% else %}
{% macro loadw() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(first=false) %}MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR11 {{ cr.spatial }} ;;
    DEC LR5 1 ;;
{% if n <= 128 %}
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR4 CR0 ;;
    INC LR14 128 ; INC LR15 128 ;;
    INC LR15 128 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR14 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR15 ;;
{% endif %}
pixel:
    SET LR8 {{ cr.tiles }} ; SET LR4 CR0 ;;
{% if n <= 128 %}
    INC LR4 1 ;;
{% else %}
    DEC LR4 1 ;;
{% endif %}
tile:
{% if n <= 128 %}
    SET LR3 LR2 ; SET LR9 {{ cr.k }} ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    SET LR3 LR2 ; SET LR9 {{ cr.k }} ; {{ loadw() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ loadw() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
channel:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ loadw() }} ; ADD LR3 LR3 {{ cr.pitch }} ;;
    {{ mac() }} ; {{ loadw() }} ;;
    {{ mac() }} ; DEC LR9 1 ; BNE LR9 CR1 channel ;;
    DEC LR8 1 ; BEQ LR8 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;
    INC LR1 1 ; DEC LR11 1 ; BEQ LR11 CR1 next_batch ;;
    BLT.S LR1 {{ cr.packed_width }} pixel ;;
    SET LR1 CR0 ; INC LR2 1 ; B pixel ;;
next_batch:
    DEC LR10 1 ; BEQ LR10 CR1 finish ;;
    SET LR11 {{ cr.spatial }} ; SET LR1 CR0 ; ADD LR6 LR6 {{ cr.batch_stride }} ;;
    SET LR2 LR6 ; B pixel ;;
finish:
    HALT ;;
{% endif %}
