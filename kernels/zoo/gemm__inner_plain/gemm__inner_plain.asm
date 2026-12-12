{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(src, first=false) %}MULT.RC.VE LR0 {{src}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro tap(branch='') %}{{mac('LR3')}} ; INC LR3 1 ; {{load_weight()}}{{branch}} ;;{% endmacro %}
{% macro finish(ds, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1{{branch}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{cr.rows}} ;;
    DEC LR8 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 {{cr.chunks}} ; {{load_weight()}} ;;
    {{mac('CR1', true)}} ; LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; SET LR3 CR0 ;;
    {{load_weight()}} ; DEC LR3 1 ; DEC LR9 1 ;;
chunk:
{% for group in range(4) %}
{% for lane in range(32) %}
{% if group < 3 or lane < 31 %}
    {{tap(' ; BEQ LR9 CR0 last_lane' if group == 3 and lane == 30 else '')}}
{% endif %}
{% endfor %}
{% endfor %}
    {{mac('LR3')}} ; INC LR3 1 ; LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ;;
    SET LR3 CR0 ;;
    {{load_weight()}} ; DEC LR3 1 ; DEC LR9 1 ; B chunk ;;
last_lane:
    {{mac('LR3')}} ; INC LR3 1 ; LD.MULT R0 LR5 {{cr.in1}} ; DEC LR6 1 ;;
{% if s0_n % 128 %}
    BEQ LR6 CR0 tail ;;
    {{finish(cr.full, ' ; B tile')}}
tail:
    {{finish(cr.tail)}}
{% else %}
    {{finish(cr.full, ' ; BNE LR6 CR0 tile')}}
{% endif %}
    SET LR8 LR2 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
