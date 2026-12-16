{# out[m, tile] = sum over k of x[m, k] * W[tile, k] (+ bias row), one MULT per (m, tile, k).
   x row m is in R0 (k along lanes); the scalar is x[m, k] picked by LR3. W rows are read
   one ahead by LD.MULT.CYCLIC (slot 0). The last k word stores the tile. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
mstart:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 {{ cr.minusone }} ; SET LR5 {{ cr.tiles }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR1 1 ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR3 {{ cr.minusone }} ; DEC LR5 1 ;;
kbody:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.km3 }} kbody ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1{% if n % 128 == 0 %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% endif %} ;;
    {% if n % 128 %}BEQ LR5 CR0 last_tile ;;{% endif %}
    {% if n % 128 %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;{% endif %}
    {% if n % 128 %}B stored ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:{% endif %}
    INC LR2 1 ; BNE LR5 CR0 tile ;;
    BLT.S LR1 {{ cr.rows }} mstart ;;
    HALT ;;
