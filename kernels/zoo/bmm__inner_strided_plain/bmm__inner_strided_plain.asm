{# Seed outer product: broadcast a scalar from the query and stream RHS
   fragments. Each fragment comes from one physical row so aligning its lanes
   never merges inputs with different row scales. #}
{% macro num(reg, value) %}
    {% if value > 255 %}
        {{ num(reg, value//16) }}
        {% for bit in range(4) %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endfor %}
        {% if value%16 %}INC {{ reg }} {{ value%16 }} ;;{% endif %}
    {% else %}
        SET {{ reg }} CR0 ;;
        {% if value %}INC {{ reg }} {{ value }} ;;{% endif %}
    {% endif %}
{% endmacro %}
{% set groups = in0_d0 %}
{% set heads = in0_d1 %}
{% set d = in1_d0 %}
{% set pitch = (d+1)//2 %}
{% set f = [64,128//d]|min if 128%d == 0 else 1 %}
{% set nf = (n+f-1)//f %}
{% set nt = (n+127)//128 %}
{% set ft = 128//f %}
{% set at = (in0_d3+127)//128 %}
{% set start = [0, in1_d2-2*heads*k]|max %}

{% macro fragment(tag, width, target) %}
{{ tag }}:
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
{% if width//8 %}
    SET LR8 {{ cr.slo }} ; SET LR9 {{ cr.shi }} ; SET LR10 {{ cr.dlo }} ;;
    SET LR11 {{ cr.dhi }} ; ADDB LRD8 LR12 ;;
    {% for i in range(width//8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; {% if i == 0 %}ADDB LRD10 LR15 ;{% else %}ADDBI LRD8 {{ 8*d }} ; ADDBI LRD10 8 ;{% endif %}
    {% if i+1 == width//8 and width%8 == 0 %}ACTIVATE.QUANTIZE identity {{ cr.widths }}.L {{ cr.qf_in1 }}.L {{ cr.rhs }} LR5 ; B {{ target }}{% endif %} ;;
    {% endfor %}
{% endif %}
{% if width%8 %}
    SET LR9 CR0 ; SET LR11 CR0 ;;
    ADDB LRD8 LR12 ; ADDB LRD10 LR15 ;;
    {% for i in range(width%8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.widths }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ;
    {% if i == 0 and width//8 %}ADDBI LRD8 {{ (width//8)*8*d }} ; ADDBI LRD10 {{ (width//8)*8 }} ;{% elif i > 0 %}ADDBI LRD8 {{ d }} ; ADDBI LRD10 1 ;{% endif %}
    {% if i+1 == width%8 %}ACTIVATE.QUANTIZE identity {{ cr.widths }}.L {{ cr.qf_in1 }}.L {{ cr.rhs }} LR5 ; B {{ target }}{% endif %} ;;
    {% endfor %}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    {{ num('LR2', start*((in1_d1+63)//64)*pitch) }}
    {{ num('LR14', 64//f-1) }}
pack_group:
    SET LR3 LR2 ; SET LR12 LR1 ;;
pack_group_align:
    BLT.S LR12 {{ cr.rowwidth }}.L pack_group_ready ;;
    DEC LR12 128 ; INC LR3 1 ; B pack_group_align ;;
pack_group_ready:
    {{ num('LR4', heads*k) }}
pack_feature:
    SET LR7 LR3 ; SET LR12 LR1 ; SET LR15 CR0 ;;
    SET LR13 CR0 ;;
    INC.MODP2 LR12 LR0 7 ;;
    {{ num('LR6', nf) }}
{% if n%f %}pack_frag:
    BEQ LR6 CR1 pack_last ;;
{% endif %}
    {{ fragment('pack_body' if n%f else 'pack_frag', f, 'pack_next') }}
{% if n%f %}{{ fragment('pack_last', n%f, 'pack_next') }}{% endif %}
pack_next:
    INC LR5 1 ; DEC LR6 1 ; BEQ LR6 CR1 pack_feature_end ;;
    INC LR15 {{ f }} ;;
    INC.MODP2 LR15 LR0 7 ;;
{% if f*d <= 255 %}
    INC LR12 {{ f*d }} ; INC LR13 1 ; BNE LR13 LR14 pack_align ;;
{% else %}
    {{ num('LR8', f*d) }}
    ADD LR12 LR12 LR8 ; INC LR13 1 ; BNE LR13 LR14 pack_align ;;
{% endif %}
    SET LR13 CR0 ; {% if d%2 %}INC LR12 64 ;{% endif %} ;;
pack_align:
    BLT.S LR12 {{ cr.rowwidth }}.L pack_frag ;;
    DEC LR12 128 ; INC LR7 1 ; B pack_align ;;
pack_feature_end:
    ADD LR3 LR3 {{ cr.jump }} ; DEC LR4 1 ; BNE LR4 CR1 pack_feature ;;
    {{ num('LR7', groups-1) }}
    INC LR1 1 ; BLT.S LR1 LR7 pack_group ;;

{% macro compute(tag, fragments, half, target) %}
{{ tag }}:
    SET LR12 LR9 ; SET LR13 LR8 ; SET LR14 CR0 ;;
    {{ num('LR10', k) }}
    {{ num('LR15', nf-fragments+1) }}
    MULT.EE LR0 CR0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR13 {{ cr.in0 }} ;;
{{ tag }}_feature:
    LD.MULT.CYCLIC LR12 {{ cr.rhs }} LR0 ;;
    {% if fragments > 1 %}
    {% if fragments <= 4 %}
    {% for j in range(fragments-1) %}
    MULT.RC.VE LR0 LR14 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{ cr.rhs }} LR0 ;;
    {% endfor %}
    {% else %}
    {{ num('LR11', fragments-1) }}
{{ tag }}_fragment:
    MULT.RC.VE LR0 LR14 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR12 1 ; DEC LR11 1 ; LD.MULT.CYCLIC LR12 {{ cr.rhs }} LR0 ; BNE LR11 CR1 {{ tag }}_fragment ;;
    {% endif %}
    {% endif %}
    MULT.RC.VE LR0 LR14 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR12 LR12 LR15 ; DEC LR10 1 ; BEQ LR10 CR1 {{ tag }}_store ;;
    INC.MODP2 LR14 CR1 7 ;;
    {% if k > 128 %}
    BNE LR14 CR0 {{ tag }}_feature ;;
    INC LR13 1 ; LD.MULT R0 LR13 {{ cr.in0 }} ; B {{ tag }}_feature ;;
    {% else %}
    B {{ tag }}_feature ;;
    {% endif %}
{{ tag }}_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; B {{ target }} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR7 CR0 ;;
    {{ num('LR4', groups) }}
group:
    {{ num('LR5', heads) }}
head:
    SET LR8 LR3 ;;
    {{ num('LR6', m) }}
row:
    SET LR9 LR1 ;;
{% if nt > 1 %}
    {{ num('LR2', nt) }}
tile:
    BNE LR2 CR1 full_tile ;;
{% endif %}
    {{ compute('tail_tile', (nf-1)%ft+1, 'H', 'row_end') }}
{% if nt > 1 %}
    {{ compute('full_tile', ft, 'L', 'tile_end') }}
tile_end:
    {{ num('LR15', ft) }}
    ADD LR9 LR9 LR15 ; INC LR7 1 ; DEC LR2 1 ; B tile ;;
{% endif %}
row_end:
    {{ num('LR15', heads*at) }}
    ADD LR8 LR8 LR15 ; DEC LR6 1 ; INC LR7 1 ; BNE LR6 CR1 row ;;
    {{ num('LR15', k*nf) }}
    ADD LR1 LR1 LR15 ; DEC LR5 1 ; BEQ LR5 CR1 group_end ;;
    {{ num('LR15', at) }}
    ADD LR3 LR3 LR15 ; B head ;;
group_end:
    {{ num('LR15', (m*heads-heads+1)*at) }}
    ADD LR3 LR3 LR15 ; DEC LR4 1 ; BNE LR4 CR1 group ;;
    HALT ;;
