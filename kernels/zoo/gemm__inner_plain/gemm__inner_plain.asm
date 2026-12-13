{% set ds = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set rq = cr.qf_in1 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro next_weight() -%}
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1
{%- endmacro %}
{% macro mac(lane, op='ADD', extra='') %}
    MULT.RC.VE LR0 {{lane}} 0 LR0 {{ds}} {{iq}} ; ACC.{{op}} ; {{next_weight()}}{{extra}} ;;
{% endmacro %}
{% macro chunk(count, repeat=false) %}
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 LR12 ;;
    {% for group in range((count + 31) // 32) %}
        {% for lane in range(group * 32, [count, (group + 1) * 32] | min) %}
            {% if repeat and lane == count - 2 %}
                {{mac('LR3', extra=' ; INC LR3 1 ; DEC LR7 1')}}
            {% elif repeat and lane == count - 1 %}
                {{mac('LR3', extra=' ; INC LR3 1 ; BNE LR7 CR0 full_chunk')}}
            {% elif lane == 0 %}
                {{mac('LR3', extra=' ; INC LR3 1 ; INC LR2 1')}}
            {% else %}
                {{mac('LR3', extra=' ; INC LR3 1')}}
            {% endif %}
        {% endfor %}
    {% endfor %}
{% endmacro %}
{% macro store(mask) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}}.L {{oq}} {{cr.out0}} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{cr.rows}} ; SET LR12 CR0 ;;
    DEC LR12 1 ;;
row:
    SET LR4 LR12 ; SET LR6 {{cr.tiles}} ;;
    {{next_weight()}} ;;
tile:
    SET LR2 LR8 ; SET LR7 {{cr.chunks}} ;;
    {{mac('CR1', 'ADD.FIRST')}}
{% if s0_k >= 128 %}
full_chunk:
    {{chunk(128, true)}}
{% endif %}
{% if s0_k % 128 %}
    {{chunk(s0_k % 128)}}
{% endif %}
    LD.MULT R0 LR5 {{cr.in1}} ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{rq}} ; ACC.ADD ; LD.MULT R0 LR5 {{cr.addend}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
{% if s0_n % 128 %}
    BEQ LR6 CR0 last_tile ;;
    {{store(cr.full)}}
    B tile ;;
last_tile:
    {{store(cr.tail)}}
{% else %}
    {{store(cr.full)}}
    BNE LR6 CR0 tile ;;
{% endif %}
    SET LR8 LR2 ; DEC LR10 1 ; BNE LR10 CR0 row ;;
    HALT ;;
