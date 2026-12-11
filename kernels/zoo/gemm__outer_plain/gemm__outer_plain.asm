{# Output rows traverse x then y, while input rows traverse y then x. #}
{% macro mac(slot, scalar, first=false) %}MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 127 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR0', 'CR1', true) }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR0', 'CR1') }} ; SET LR2 LR8 ; SET LR9 {{ cr.k }} ; SET LR3 CR0 ;;
    DEC LR3 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if k <= 128 %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
fast_scalar:
    {{ mac('LR0', 'LR3') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ;;
    {{ mac('LR0', 'LR3') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR9 1 ; BNE LR9 CR1 fast_scalar ;;
    DEC LR4 1 ; B scalar_done ;;
{% else %}
scalar:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR0', 'LR3') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ;;
    {{ mac('LR0', 'LR3') }} ; DEC LR9 1 ; BEQ LR9 CR1 scalar_done ;;
    BLT.S LR3 LR15 scalar ;;
    SET LR3 CR0 ; INC LR2 1 ;;
    DEC LR3 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; B scalar ;;
{% endif %}
scalar_done:
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR5 ;;
    INC LR5 1 ; DEC LR10 1 ; ADD LR8 LR8 {{ cr.chunks }} ;;
    BNE LR10 CR0 row ;;
done:
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR6 {{ cr.width }} ; SET LR7 CR0 ;;
    SET LR8 {{ cr.rows }} ; SET LR9 CR0 ;;
    INC LR9 127 ; DEC LR2 1 ;;
pack_pixel:
    SET LR1 CR0 ; SET LR5 LR14 ; LD.MULT R0 LR3 {{ cr.tmp }} ;;
    INC LR3 1 ; DEC LR1 1 ;;
pack_lane:
    MULT.EE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.pairtail }}.H ; INC LR1 1 ; INC LR2 1 ; DEC LR5 1 ;;
    BNE LR2 LR9 pack_no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
pack_no_store:
    BEQ LR5 CR0 pack_pixel_done ;;
    BNE LR1 LR9 pack_lane ;;
    SET LR1 CR0 ; LD.MULT R0 LR3 {{ cr.tmp }} ;;
    INC LR3 1 ; DEC LR1 1 ; B pack_lane ;;
pack_pixel_done:
    DEC LR6 1 ; DEC LR8 1 ; INC LR7 1 ;;
    BEQ LR6 CR0 pack_row_end ;;
    BEQ LR7 CR1 pack_pixel ;;
    SET LR7 CR0 ; BLT.S LR2 CR0 pack_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pairtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; SET LR2 CR0 ;;
    DEC LR2 1 ; B pack_pixel ;;
pack_row_end:
{% if out0_d3 % 2 %}
    BLT.S LR2 CR0 pack_odd_padding ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
pack_odd_padding:
{% if (2 * out0_d1 + 127) // 128 > (out0_d1 + 127) // 128 %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
{% for i in range((2 * out0_d1 + 127) // 128 - (out0_d1 + 127) // 128) %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endfor %}
{% endif %}
    B pack_next_row ;;
{% else %}
    BLT.S LR2 CR0 pack_next_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pairtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endif %}
pack_next_row:
    SET LR2 CR0 ; SET LR7 CR0 ; SET LR6 {{ cr.width }} ;;
    DEC LR2 1 ; BNE LR8 CR0 pack_pixel ;;
    HALT ;;
