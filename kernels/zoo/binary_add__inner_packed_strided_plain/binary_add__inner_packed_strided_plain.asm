{% set a = out0_d0 %}
{% set b = out0_d1 %}
{% set d = out0_d2 %}
{% set stride = a * b // 128 %}
{% set rem = a * b % 128 %}
{% set period = 1 if d % 128 == 0 else 2 if d % 64 == 0 else 4 if d % 32 == 0 else 8 if d % 16 == 0 else 16 %}

// The strided view reads flat index i + A*j + A*B*k from in0.
// in1 instead pads each k slice to a row boundary. LR9:LR8 is
// the row:lane of i + A*j, shared by both inputs at k=0.
{% macro segment(start, count, endrow, tag) %}
{% if start == 0 %}
    SET LR3 LR9 ; SET LR4 LR9 ; SET LR5 LR8 ;;
    SET LR6 LR8 ;;
    INC LR6 128 ;;
{% endif %}
    SET LR12 CR0 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% if count > 1 %}
    INC LR12 {{ count - 1 }} ;;
gather_{{ tag }}:
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R1 LR4 {{ cr.in1 }} ; INC LR2 1 ; ADD LR3 LR3 {{ cr.step0 }} ;;
{% if rem %}
    INC LR5 {{ rem }} ;;
    BLT.S LR5 {{ cr.row_width }} next_{{ tag }} ;;
    DEC LR5 128 ; INC LR3 1 ;;
next_{{ tag }}:
{% endif %}
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; LD.MULT R0 LR3 {{ cr.in0 }} ; DEC LR12 1 ; ADD LR4 LR4 {{ cr.step1 }} ; BNE LR12 {{ cr.one }} gather_{{ tag }} ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R1 LR4 {{ cr.in1 }} ; INC LR2 1 {% if start + count < d %}; ADD LR3 LR3 {{ cr.step0 }} {% endif %} ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L {% if start + count < d %}; ADD LR4 LR4 {{ cr.step1 }} {% endif %}{% if endrow %}; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 {% endif %} ;;
{% if rem and start + count < d %}
    INC LR5 {{ rem }} ;;
    BLT.S LR5 {{ cr.row_width }} last_{{ tag }} ;;
    DEC LR5 128 ; INC LR3 1 ;;
last_{{ tag }}:
{% endif %}
{% if endrow %}
    INC LR1 1 ;;
    SET LR2 {{ cr.minus_one }} ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
batch:
    SET LR8 LR10 ; SET LR9 CR0 ; SET LR11 CR0 ;;
    SET LR2 {{ cr.minus_one }} ;;
block:
{% for j in range(period) %}
    {% set cut = 128 - j * d % 128 %}
    {% set n = [cut, d] | min %}
    {{ segment(0, n, (j*d+n)%128 == 0, j ~ '_0') }}
    {% if d > n %}
        {% set n2 = [128, d-n] | min %}
        {{ segment(n, n2, n2 == 128, j ~ '_1') }}
        {% if d > n+n2 %}
            {{ segment(n+n2, d-n-n2, false, j ~ '_2') }}
        {% endif %}
    {% endif %}
    INC LR8 {{ a }} ;;
    BLT.S LR8 {{ cr.row_width }} col_{{ j }} ;;
    DEC LR8 128 ; INC LR9 1 ;;
col_{{ j }}:
{% endfor %}
    INC LR11 {{ period }} ;;
    BLT.S LR11 LR15 block ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.out0_d0 }} batch ;;
    HALT ;;
