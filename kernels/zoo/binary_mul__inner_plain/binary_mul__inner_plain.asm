{# The scalar is synthesized once as rsqrt(36).  The two stored rows of
   each pair are placed directly in the packed output accumulator. #}
{% macro packed(n) %}
{% set w = in0_d3 %}
{% set chunks = (w + 127) // 128 %}
{% set outrows = (n * w + 127) // 128 %}
{% for o in range(outrows) %}
    {% set remaining = [128, n*w-o*128] | min %}
    {% set ns = namespace(pos=0) %}
    {% for part in range(3) %}
        {% if ns.pos < remaining %}
            {% set linear = o*128 + ns.pos %}
            {% set row = linear // w %}
            {% set col = linear % w %}
            {% set source = row*chunks + col//128 %}
            {% set src = col % 128 %}
            {% set length = [remaining-ns.pos, w-col, 128-src] | min %}
    SET LR4 LR1 ;;
    INC LR4 {{ source }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
            {% if length == 128 and ns.pos == 0 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
            {% else %}
    SET LR10 {{ cr.indices_lo }} ; SET LR11 {{ cr.indices_hi }} ; SET LR12 {{ cr.indices_lo }} ;;
    SET LR13 {{ cr.indices_hi }} ; ADDBI LRD10 {{ src }} ;;
    ADDBI LRD12 {{ ns.pos }} ;;
                {% for i in range(0, length, 8) %}
                    {% set count = [8, length-i] | min %}
                    {% if count < 8 %}
    ADDBI LRD10 {{ count-8 }} ; ADDBI LRD12 {{ count-8 }} ;;
                    {% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 {{ 8-count }} {% if i > 0 %}; ADDBI LRD10 8 ; ADDBI LRD12 8{% endif %} ;;
                {% endfor %}
            {% endif %}
            {% set ns.pos = ns.pos + length %}
        {% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if o == outrows-1 %}{{ cr.ds_tail2 if n == 2 else cr.ds_tail1 }}.L{% else %}{{ cr.ds_full }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
    INC LR1 {{ n*chunks }} ;;
{% if n == 1 and ((2*w+127)//128 > outrows) %}
    INC LR2 {{ (2*w+127)//128-outrows }} ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 CR1 ;;
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; BLT.S LR4 LR7 scale_loop ;;
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    DEC LR2 1 ;;
plane:
    SET LR6 CR0 ;;
    {% if in0_d2 >= 2 %}
pair:
    {{ packed(2) }}
    INC LR6 1 ; BLT.S LR6 {{ cr.pair_per_plane }} pair ;;
    {% endif %}
    {% if in0_d2 % 2 %}
    {{ packed(1) }}
    {% endif %}
    INC LR5 1 ; BLT.S LR5 {{ cr.planes }} plane ;;
    HALT ;;
