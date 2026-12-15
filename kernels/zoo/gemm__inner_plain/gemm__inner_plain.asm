{% macro load(slot) %}LD.MULT.CYCLIC LR4 {{cr.w}} {{slot}} ; INC LR4 1{% endmacro %}
{% macro mul(slot, lane, first=false) %}MULT.RC.VE {{slot}} {{lane}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 127 ; SET LR13 CR0 ;;
    INC LR1 1 ; DEC LR13 1 ;;
    SET LR8 CR0 ; SET LR10 {{cr.rows}} ; DEC LR5 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    DEC LR4 1 ;;
tile:
    {{load('LR0')}} ; SET LR2 LR8 ; SET LR9 {{cr.chunks}} ;;
    {{mul('LR0', 'CR1', true)}} ; {{load('LR1')}} ;;
    {{mul('LR1', 'CR1')}} ; LD.MULT R0 LR2 {{cr.in0}} ;;
chunk:
    SET LR7 CR0 ; SET LR3 CR0 ;;
    INC LR7 126 ;;
    {{load('LR0')}} ; BNE LR9 CR0 lane ;;
    SET LR7 {{cr.end}} ; BLT.S {{cr.end}} CR0 last_lane ;;
lane:
    {{mul('LR0', 'LR3')}} ; {{load('LR1')}} ;;
    {{mul('LR1', 'LR11')}} ; {{load('LR0')}} ; SET LR11 LR3 ; INC LR3 1 ; BLT.S LR3 LR7 lane ;;
last_lane:
    {{mul('LR0', 'LR3')}} ; {{load('LR1')}} ; BEQ LR9 CR0 finish ;;
    {{mul('LR1', 'LR3')}} ; LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; DEC LR9 1 ; B chunk ;;
finish:
    {{mul('LR1', 'LR3')}} ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; LD.MULT R0 LR13 {{cr.const}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; DEC LR6 1 ;;
    {% if s0_n % 128 %}BEQ LR6 CR0 last ;;{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; BNE LR6 CR0 tile ;;
    {% if s0_n % 128 %}B row_done ;;
last:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
row_done:
    {% endif %}
    ADD LR8 LR8 {{cr.chunks}} ; DEC LR10 1 ;;
    INC LR8 1 ; BNE LR10 CR0 row ;;
    HALT ;;
