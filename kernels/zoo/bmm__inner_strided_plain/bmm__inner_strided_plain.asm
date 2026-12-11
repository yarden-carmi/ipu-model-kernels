{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% if 0 < value <= 127 %}
    INC {{ reg }} {{ value }} ;;
    {% else %}
    {% for bit in range(32) %}
        {% if value >= (2 ** (31-bit)) %}
            {% if bit and value >= (2 ** (32-bit)) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endif %}
            {% if (value // (2 ** (31-bit))) % 2 %} INC {{ reg }} 1 ;; {% endif %}
        {% endif %}
    {% endfor %}
    {% endif %}
{% endmacro %}

{% macro store(ds=cr.width ~ '.L') %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6
{% endmacro %}
{% macro mac(first) %}
    MULT.RC.VE LR12 LR10 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{% endmacro %}

{# Each RHS feature is a vector of columns. A negative cyclic shift places
   its contribution directly in the packed output row. #}
{% macro chunk(tag, first, offset) %}
    SET LR12 LR13 ; SET LR9 LR8 {% if n < 128 %}; LD.MASK LR15 {{ cr.masks }}{% endif %} ;;
    {% if offset %}DEC LR12 {{ offset }} ;;{% endif %}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ; SET LR10 CR0 ;;
    {% if k <= 128 %}
    {% if k == 1 %}
    {{ mac(first) }} ;;
    {% else %}
    DEC LR10 1 ;;
    {{ mac(first) }} ; INC LR10 1 ; ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ;;
    {% if k > 2 %}
{{ tag }}_features:
    {{ mac(false) }} ; INC LR10 1 ; ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ; BLT.S LR10 LR11 {{ tag }}_features ;;
    {% endif %}
    {{ mac(false) }} ; INC LR10 1 ;;
    {% endif %}
    {% else %}
    {{ mac(first) }} ; INC LR10 1 ; ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ;;
    {{ imm('LR11', k-1) }}
{{ tag }}_features:
    BEQ LR10 LR13 {{ tag }}_next_a ;;
    BEQ LR11 CR1 {{ tag }}_last ;;
    {{ mac(false) }} ; INC LR10 1 ; DEC LR11 1 ; ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR13 ; B {{ tag }}_features ;;
{{ tag }}_next_a:
    INC LR4 1 ; SET LR10 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ; B {{ tag }}_features ;;
{{ tag }}_last:
    {{ mac(false) }} ; DEC LR4 {{ (k-1)//128 }} ;;
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    SET LR13 CR0 ; DEC LR6 1 ;;
    INC LR13 128 ;;
    {% if n < 128 %}
    SET LR15 CR0 ;;
    {# A packed row repeats the same lane masks at each row boundary. #}
    {% set masks_per_row = 128//n if 128%n == 0 else 9 %}
    {% for slot in range([9,masks_per_row] | min) %}
    MULT.VE LR13 {{ cr.one }} 0 LR0 {{ cr.width }}.L {{ cr.single }}.H ; ACC.ADD.FIRST ; SET LR12 CR0 ;;
    {% set offset = (slot*n%128)//8 %}
    {% if offset > 0 %}INC LR12 {{ offset }} ;;{% endif %}
    {% for byte in range(n//8) %}
    MULT.VE LR13 {{ cr.negative }} 0 LR0 {{ cr.width }}.L {{ cr.single }}.H ; AGG.SUM.FIRST LR12 {{ cr.single }}.L {% if byte %}; INC LR12 1{% endif %} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.single }}.H {{ cr.masks }} LR15 ;;
    {% if not loop.last %}INC LR15 1 ;;{% endif %}
    {% endfor %}
    {% endif %}
    {{ imm('LR7', in0_d1*k*((in1_d1+127)//128)) }}
    {{ imm('LR1', in0_d0) }}
    {% if 2 < k <= 128 %}{{ imm('LR11', k-2) }}{% endif %}
group:
    {{ imm('LR2', in0_d1) }}
head:
    SET LR4 LR3 ;;
    {{ imm('LR5', m) }}
pack:
    {{ imm('LR14', ((9*out0_d3+1023)//1024)*8) }}
    {% if n < 128 %}SET LR15 CR0 ;;{% endif %}
    {% for slot in range(9) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR8 LR7 ;;
    {% if n < 128 %}
    {% set offset = slot*n % 128 %}
    {{ chunk('slot' ~ slot, offset == 0, offset) }}
    {% if offset+n >= 128 or slot == 8 %}
    {{ store(cr.width ~ ('.L' if offset+n == 128 else '.H')) }} ; INC LR6 1 ; DEC LR14 1 ; DEC LR5 1 ;;
    BEQ LR5 CR0 padding ;;
    {% else %}
    DEC LR5 1 ;;
    BEQ LR5 CR0 partial ;;
    {% endif %}
    ADD LR4 LR4 {{ cr.astep }} ; {% if (slot+1)*n%128 == 0 %}SET LR15 CR0{% else %}INC LR15 1{% endif %} ;;
    {% else %}
    {{ imm('LR15', (n+127)//128) }}
tile{{ slot }}:
    {{ chunk('slot' ~ slot, true, 0) }}
    {{ store() }} ; INC LR6 1 ; DEC LR14 1 ; DEC LR15 1 ;;
    INC LR8 1 ; BNE LR15 CR0 tile{{ slot }} ;;
    ADD LR4 LR4 {{ cr.astep }} ; DEC LR5 1 ;;
    BEQ LR5 CR0 padding ;;
    {% endif %}
    {% endfor %}
    B padding ;;
{% if n < 128 %}
partial:
    {{ store(cr.lastwidth ~ '.L') }} ; INC LR6 1 ; DEC LR14 1 ;;
{% endif %}
padding:
    BEQ LR14 CR0 pack_done ;;
pad_row:
    {{ store(cr.lastwidth ~ '.H') }} ; INC LR6 1 ; DEC LR14 1 ; BNE LR14 CR1 pad_row ;;
pack_done:
    BNE LR5 CR0 pack ;;
    {{ imm('LR4', k*((in1_d1+127)//128)) }}
    ADD LR3 LR3 {{ cr.astride }} ; ADD LR7 LR7 LR4 ; DEC LR2 1 ; BNE LR2 CR1 head ;;
    {{ imm('LR4', (in0_d2-1)*in0_d1*((in0_d3+127)//128)) }}
    {{ imm('LR8', (in1_d2-in0_d1*k)*((in1_d1+127)//128)) }}
    ADD LR3 LR3 LR4 ; ADD LR7 LR7 LR8 ; DEC LR1 1 ; BNE LR1 CR1 group ;;
    HALT ;;
