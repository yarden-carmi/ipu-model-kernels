    {% set packv = 2 if in0_d2 <= 64 else 1 %}
    {% set chunksv = (in0_d2 * packv + 127) // 128 %}
    {% if chunksv == 1 and in0_d3 % packv == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 {{ cr.rows }} ;;
    DEC LR7 1 ;;
    SET LR8 LR7 ;;
    DEC LR8 1 ; INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BEQ LR7 CR0 final ;;
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; ADD LR4 LR1 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; BLT.S LR1 LR8 loop ;;
final:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
    {% else %}
    {% macro row(ds) %}
        LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 LR1 ;;
        LD.MULT R1 LR1 {{ cr.operand }} ;;
        MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
        MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    {% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR2 128 ;;
block_loop:
    SET LR3 CR0 ;;
    BEQ LR3 {{ cr.chunks_last }} tail_row ;;
chunk_loop:
    {{ row(cr.ds_full ~ '.L') }}
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.chunks_last }} chunk_loop ;;
tail_row:
    BEQ LR5 {{ cr.blocks_last }} final_row ;;
    {{ row(cr.ds_last ~ '.L') }}
    INC LR1 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.blocks }} block_loop ;;
    HALT ;;
final_row:
    {{ row(cr.ds_final ~ '.L') }}
    HALT ;;
    {% endif %}
