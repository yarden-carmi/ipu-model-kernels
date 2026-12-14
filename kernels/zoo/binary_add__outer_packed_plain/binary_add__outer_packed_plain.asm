    # Both operands must pass through MULT to reach ACC (add via *1 twice).
    # Layout: lanes=d0, rows=[d1,d2,d3], pack items of d3 per row. Rows are
    # sequential; each block (one d1,d2) has full groups then a last group
    # whose store uses the shorter tail ds. Final row peeled.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BEQ {{ cr.last_row }} CR0 finalrow ;;
    {% set P = 64 if in0_d0 == 1 else (128 // in0_d0 if 128 // in0_d0 < 64 else 64) %}
    {% set G = (in0_d3 + P - 1) // P %}
    {% macro fullrow(branch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; ADD LR4 LR1 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 {{ branch }} ;;
    {% endmacro %}
blockloop:
    {% if G > 33 %}
    SET LR5 CR0 ;;
    BEQ LR5 {{ cr.last_full }} lastentry ;;
fullloop:
    {{ fullrow('; INC LR5 1 ; BLT.S LR5 ' + cr.full_limit + ' fullloop') }}
    {% elif G > 1 %}
    {% for i in range(G - 1) %}
    {{ fullrow('') }}
    {% endfor %}
    {% endif %}
    {% if G > 33 %}lastentry:
    {% endif %}
    BEQ LR1 {{ cr.last_row }} finalrow ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; ADD LR4 LR1 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_block }} blockloop ;;
    HALT ;;
finalrow:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
