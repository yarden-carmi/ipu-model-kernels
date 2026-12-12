{% set chunks = (s0_k + 127) // 128 %}
{% set tail_k = (s0_k - 1) % 128 + 1 %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro load() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(next=true, extra='') %}
    MULT.RC.VE LR0 LR6 0 LR0 {{full}} {{qi}} ; ACC.ADD{% if next %} ; {{load()}}{% endif %}{{extra}} ;;
{% endmacro %}
{% macro finish(ds) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR10 {{cr.s0_m}} ;;
row:
    SUB LR4 LR0 CR1 ; SET LR8 {{cr.tiles}} ;;
tile:
    {{load()}} ; SET LR5 LR2 ; SET LR7 {{cr.chunks}} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; {{load()}} ;;
{% if chunks > 1 %}
chunk:
    LD.MULT R0 LR5 {{cr.in0}} ; INC LR5 1 ; SUB LR6 LR0 CR1 ; DEC LR7 1 ; BEQ LR7 CR1 final_k ;;
lane:
    {{mac(true, ' ; INC LR6 1 ; BLT.S LR6 ' ~ cr.penultimate ~ ' lane')}}
    {{mac(true, ' ; INC LR6 1 ; B chunk')}}
{% else %}
    LD.MULT R0 LR5 {{cr.in0}} ; INC LR5 1 ; SUB LR6 LR0 CR1 ;;
{% endif %}
final_k:
{% if tail_k > 1 %}
    {{mac(true, ' ; INC LR6 1 ; BLT.S LR6 ' ~ cr.last ~ ' final_k')}}
{% endif %}
    {{mac(false, ' ; INC LR6 1 ; LD.MULT R0 LR1 ' ~ cr.in1)}}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.qf_in1}}.L ; ACC.ADD ; DEC LR8 1 ;;
{% if s0_n % 128 %}
    BEQ LR8 CR0 tail ;;
    {{finish(cr.full)}}
    INC LR1 1 ; B tile ;;
tail:
    {{finish(cr.tail)}}
{% else %}
    {{finish(cr.full)}}
    INC LR1 1 ; BNE LR8 CR0 tile ;;
{% endif %}
    SET LR2 LR5 ; DEC LR10 1 {% if s0_n % 128 %}; INC LR1 1{% endif %} ; BNE LR10 CR1 row ;;
    HALT ;;
