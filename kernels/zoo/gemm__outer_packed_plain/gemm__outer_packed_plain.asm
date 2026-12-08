{% macro mac(i, fin=false) %}
{% if fin and i == 127 %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
{% else %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR3 1{% if fin %}{% if k % 128 != 0 %} ; BEQ LR3 {{ cr.kend }} final_last{% endif %}{% else %}{% if i == 1 %} ; INC LR7 1{% elif i == 125 %} ; DEC LR5 1{% elif i == 127 %} ; BNE LR5 CR0 chunk{% endif %}{% endif %} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR1 {{ cr.d0m1 }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    DEC LR10 1 ; INC LR11 128 ; DEC LR12 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ; SET LR8 {{ cr.Cm1 }} ;;
    INC LR8 2 ;;
d0_start:
    SET LR9 {{ cr.nm1 }} ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 1 ; INC LR7 1 ; SET LR13 CR0 ;;
out_start:
    SET LR13 CR0 ;;
tile_loop:
    LD.MULT R0 LR7 {{ cr.w }} ; ADD LR4 LR2 LR13 ; SET LR5 {{ cr.Cm1 }} ;;
    MULT.RC.VE LR11 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR7 1 ; BEQ LR5 CR0 final ;;
chunk:
    LD.MULT R0 LR7 {{ cr.w }} ; SET LR3 LR12 ;;
{% for i in range(32) %}
    {{ mac(i * 4) }}{{ mac(i * 4 + 1) }}{{ mac(i * 4 + 2) }}{{ mac(i * 4 + 3) }}
{% endfor %}
final:
    LD.MULT R0 LR7 {{ cr.w }} ; SET LR3 LR12{% if k % 128 != 0 %} ; BLT.S {{ cr.kend }} LR12 final_last{% endif %} ;;
{% for i in range(32) %}
    {{ mac(i * 4, true) }}{{ mac(i * 4 + 1, true) }}{{ mac(i * 4 + 2, true) }}{{ mac(i * 4 + 3, true) }}
{% endfor %}
{% if k % 128 != 0 %}
    B store ;;
final_last:
{% for i in range(3) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if i < 2 %} ; INC LR3 1{% endif %} ;;
{% endfor %}
{% endif %}
store:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR10 ; INC LR10 1 ; SET LR7 LR6 ; INC LR13 1 ; LD.MULT R0 LR0 {{ cr.scale_row }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    {% if in0_d1 % 64 != 0 %}
    BEQ LR13 {{ cr.pitch }} tail_store ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    {% if in0_d1 % 64 != 0 %}
    B stored ;;
tail_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
stored:
    {% endif %}
    BLT.S LR13 {{ cr.pitch }} tile_loop ;;
    ADD LR7 LR6 LR8 ; ADD LR6 LR6 LR8 ; DEC LR9 1 ; BNE LR9 CR0 out_start ;;
    ADD LR2 LR2 LR14 ; DEC LR1 1 ; BNE LR1 CR0 d0_start ;;
    HALT ;;
