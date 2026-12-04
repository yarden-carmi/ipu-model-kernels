{% set chunks = (out0_d2 + 127) // 128 %}
{% if chunks <= 32 %}
{% macro add_chunk(last) %}
    MULT.EE LR5 CR1 0 LR7 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR1 1 ;;
    MULT.VE LR7 CR1 0 LR7 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail ~ '.L' if last else 'CR15.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR0 1{% if last %} ; INC LR4 1 ; INC LR5 1 ; BLT.S LR4 LR6 row_loop{% endif %} ;;
{% endmacro %}
    SET LR1 {{ cr.minus_one }} ; SET LR8 {{ cr.rows }} ; INC LR6 127 ;;
    DEC LR8 1 ;;
tile_loop:
    SET LR5 CR1 ; BLE.S LR6 LR8 load_tile ;;
    SET LR6 LR8 ;;
load_tile:
    LD.MULT R1 LR3 {{ cr.in1 }} ; INC LR5 127 ;;
row_loop:
{% for i in range(chunks) %}
{{ add_chunk(i == chunks - 1) }}
{% endfor %}
    INC LR6 128 ; INC LR3 1 ; BLT.S LR4 {{ cr.rows }} tile_loop ;;
    HALT ;;
{% else %}
    SET LR5 CR1 ; SET LR6 CR1 ; SET LR1 {{ cr.minus_one }} ;;
    INC LR5 127 ; INC LR6 255 ;;
outer:
    LD.MULT R1 LR3 {{ cr.in1 }} ; SET LR2 CR0 ;;
inner:
    LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR2 1 ;;
    MULT.EE LR5 CR1 0 LR7 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    BEQ LR2 {{ cr.width }} last ;;
    MULT.VE LR7 CR1 0 LR7 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; B advance ;;
last:
    MULT.VE LR7 CR1 0 LR7 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR4 1 ; INC LR5 1 ;;
    INC LR0 1 ;;
    BEQ LR4 {{ cr.rows }} finish ;;
    BLT.S LR5 LR6 outer ;;
    SET LR5 CR1 ; INC LR3 1 ;;
    INC LR5 127 ; B outer ;;
advance:
    INC LR0 1 ; B inner ;;
finish:
    HALT ;;
{% endif %}
