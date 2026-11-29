{% set B = out0_d1 %}
{% set C = out0_d2 %}
{% set batches = out0_d0 %}
{% set P = C // 16 %}
{% set W = (C + 127) // 128 %}
{% set S = 4 * B %}
{% set compensate = true %}
{% set main_qf = (cr.qf_in0 ~ '.L') if compensate else (cr.scratch_qf ~ '.H') %}
{% macro shift(reg, n) %}
    {% if n > 0 %}INC {{ reg }} {{ n }} ;{% elif n < 0 %}DEC {{ reg }} {{ -n }} ;{% endif %}
{% endmacro %}
{% macro move(lane, fmt, mask=0) %}
    MULT.VE {{ lane }} CR1 0 LR0 CR15.L {{ fmt }} ; ACC.RESHAPE LRD2 LRD4 {{ mask }} ;
{% endmacro %}

{% if B <= 16 %}
// A short sequence fits in two gathers; no intermediate quantization is needed.
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ;;
    ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;
    ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;
    INC LR12 {{ batches - 1 }} ;;
short_batch:
    SET LR6 CR0 ; SET LR13 CR0 ;;
    INC LR13 16 ;;
short_period:
{% macro short_column(k) %}
    SET LR15 LR10 ; SET LR4 {{ cr.seq_lo }} ; SET LR5 {{ cr.seq_hi }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {% set prev = namespace(lane=0) %}
    {% for i in range(B//8) %}
        {% set z = k*S+32*i %}
        {% set n = z+ (32 if i+1 < B//8 else S-32*i) %}
        {% set row = z//C*W+z%C//128 %}
        {% set mid = (z+16)//C*W+(z+16)%C//128 %}
        {% set nr = n//C*W+n%C//128 %}
        {% set lane = z%C%128 %}
        {{ move('LR15', cr.qf_in0 ~ '.L') }} {{ shift('LR15', lane-prev.lane) }} {% if i %}ADDBI LRD4 8 ;{% endif %}
        {% if mid != row %}
            INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
            {{ move('LR15', cr.qf_in0 ~ '.L', 4) }} {{ shift('LR15', -16-lane) }}
        {% endif %}
        {{ shift('LR6', nr-(mid if mid != row else row)) }}
        {% if i+1 < B//8 %}LD.MULT R0 LR6 {{ cr.in0 }} ;;{% else %}LD.MULT R0 LR1 {{ cr.in1 }} ;;{% endif %}
        {% set prev.lane = -16 if mid != row else lane %}
    {% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.masks }}.H {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; {% if k+1 == P %}DEC LR13 1 ; BNE LR13 CR1 short_period ;;{% else %}INC LR14 1 ;;{% endif %}
{% endmacro %}
{% for k in range(P) %}{{ short_column(k) }}{% endfor %}
    INC LR10 1 ; BLT.S LR10 LR12 short_batch ;;
    HALT ;;
{% else %}
// Each scratch tile contains P channels of eight consecutive sequence positions.
batch:
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR8 CR0 ;;
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; SET LR14 {{ cr.counts }}.L ;;
    ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;
    ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;
group:
    SET LR15 CR0 ; SET LR13 CR0 ;;
    INC LR13 16 ;;
    {% for p in range(P-1) %}BEQ LR12 LR15 phase_{{p}} ; INC LR15 1 ;;{% endfor %}
{% macro phase(p) %}
phase_{{p}}:
    SET LR6 LR11 ;;
    {% if p >= 8 %}INC LR6 1 ;;{% endif %}
tile_{{p}}:
    SET LR4 {{ cr.seq_lo }} ; SET LR5 {{ cr.seq_hi }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    SET LR15 LR10 ;;
    {% set prev = namespace(lane=0) %}
    {% for k in range(P) %}
        {% set z = 16*p + k*S %}
        {% set nz = z+S %}
        {% set row = z//C*W + z%C//128 %}
        {% set mid = (z+16)//C*W + (z+16)%C//128 %}
        {% set nr = nz//C*W + nz%C//128 %}
        {% set lane = z%C%128 %}
        {% set nl = nz%C%128 %}
        {{ move('LR15', cr.qf_in0 ~ '.L') }}
        {{ shift('LR15', lane-prev.lane) }} {% if k %}ADDBI LRD4 8 ;{% endif %}
        {% if mid != row %}
            INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
            {{ move('LR15', cr.qf_in0 ~ '.L', 4) }}
            {{ shift('LR15', -16-lane) }}
        {% endif %}
        {{ shift('LR6', nr-(mid if mid != row else row)) }}
        {% if k+1 < P %}
            LD.MULT R0 LR6 {{ cr.in0 }} ;;
        {% else %}
            ACTIVATE.QUANTIZE identity {{ cr.masks }}.L {{ main_qf }} {{ cr.tiles }} LR8 ;;
        {% endif %}
        {% set prev.lane = -16 if mid != row else lane %}
    {% endfor %}
    {% if compensate %}
    LD.MULT R0 LR8 {{ cr.tiles }} ; ADD LR7 LR8 {{ cr.plane }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.SUB ;
    ACTIVATE.QUANTIZE identity {{ cr.masks }}.L {{ cr.scratch_qf }}.L {{ cr.tiles }} LR7 ;
    {% endif %}
    INC LR8 1 ; DEC LR13 1 ; BNE LR13 CR1 tile_{{p}} ;;
    SET LR12 CR0 {% if p+2 >= P %}; INC LR11 {{ (p+2)//P*W }}{% endif %} ;;
    {% if (p+2)%P %}INC LR12 {{ (p+2)%P }} ;;{% endif %}
    DEC LR14 1 ; BNE LR14 CR1 group ;;
    B emit_setup ;;
{% endmacro %}
{{ phase(P-1) }}
{% for p in range(P-1) %}{{ phase(p) }}{% endfor %}

emit_setup:
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR15 {{ cr.plane }} ;;
    INC LR11 15 ; INC LR12 {{ batches - 1 }} ; ADD LR15 LR15 LR15 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    INC LR14 128 ;;
tile_columns:
    SET LR7 CR0 ; SET LR9 {{ cr.counts }}.H ;;
column:
{% macro pass(block, groups, qf, residual, ds) %}
    {% if block %}ADD LR6 LR8 LR14 ;{% else %}SET LR6 LR8 ;{% endif %} SET LR4 LR2 ;;
    SET LR5 LR3 ; {% if residual %}ADD LR6 LR6 {{ cr.plane }} ;{% endif %} LD.MULT R0 LR6 {{ cr.tiles }} ;;
    {% for i in range(groups) %}
        {{ move('LR7', qf) }} {% if i %}ADDBI LRD4 8 ;{% endif %} {% if i+1 < groups %}INC LR6 16 ; LD.MULT R0 LR6 {{ cr.tiles }} ;{% endif %}
        {% if i+1 == groups %}
            {% if not compensate %}LD.MULT R0 LR1 {{ cr.in1 }} ;
            {% elif not residual %}ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.tiles }} LR15 ;
            {% else %}LD.MULT R0 LR15 {{ cr.tiles }} ;{% endif %}
        {% endif %} ;;
    {% endfor %}
{% endmacro %}
{% for block in range((B+127)//128) %}
    {% set groups = [16, B//8-16*block]|min %}
    {% set ds = 'CR15.L' if groups == 16 else cr.masks ~ '.H' %}
    {{ pass(block, groups, main_qf, false, ds) }}
    {% if compensate %}
    {{ pass(block, groups, cr.scratch_qf ~ '.L', true, ds) }}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    {% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;
    {% if block+1 == (B+127)//128 %}INC LR7 8 ; DEC LR9 1 ; BNE LR9 CR1 column ;;{% else %};;{% endif %}
{% endfor %}
    INC LR8 1 ; BLT.S LR8 LR11 tile_columns ;;
    INC LR10 1 ; BLT.S LR10 LR12 batch ;;
    HALT ;;
{% endif %}
