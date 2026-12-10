{% set a = out0_d0 %}
{% set b = out0_d1 %}
{% set d = out0_d2 %}
{% set full = a*b//128 %}
{% set rem = a*b%128 %}
{% set period = 1 if d%128 == 0 else 2 if d%64 == 0 else 4 if d%32 == 0 else 8 %}

    SET LR1 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;; SET LR0 CR0 ; SET LR13 CR0 ;; INC LR13 128 ; DEC LR1 1 ;;
transpose_k:
    SET LR8 CR0 ; SET LR11 CR0 ; SET LR10 LR3 ;;
transpose_block:
    SET LR2 CR0 ; SET LR12 CR0 ; SET LR4 LR10 ;; DEC LR2 1 ; INC LR12 32 ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
transpose_col:
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR2 1 ; ADD LR4 LR4 {{ cr.input_step }} ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR2 1 ; ADD LR4 LR4 {{ cr.input_step }} ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR2 1 ; ADD LR4 LR4 {{ cr.input_step }} ; DEC LR12 1 ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR2 1 ; SET LR4 LR10 ; LD.MULT R0 LR10 {{ cr.in1 }} ;;
    INC LR8 1 ; BLT.S LR0 LR12 transpose_col ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.scalar }}.H {{ cr.transposed }} LR1 ; INC LR1 1 ; INC LR11 32 ;;
    BLT.S LR8 LR13 transpose_no_wrap ;;
    SET LR8 CR0 ; INC LR10 1 ;;
transpose_no_wrap:
    BLT.S LR11 LR15 transpose_block ;;
    INC LR3 {{ (b+127)//128 }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.out0_d2 }} transpose_k ;;

// In the two input layouts the view index i+A*j is already on
// the lanes. Add there, before changing the order of the results.
{% macro sum_row(shift, partial) %}
    {% if shift %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR7 LR3 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 64 {% if not partial %}; INC LR7 1 ; INC LR9 128 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR9 {% endif %} ;;
    MULT.RC.VE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.transposed }} ; SET LR7 LR4 ;;
    {% else %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.transposed }} ; SET LR7 LR4 ;;
    {% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.scalar }}.H ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.half ~ '.L' if partial else 'CR15.L' }} {{ cr.scalar }}.H {{ cr.sums }} LR7 ; INC LR4 1 ; {% if not partial or shift %}INC LR3 1 ;{% endif %} {% if not partial %} BLT.S LR0 LR5 sum_{{ shift }} {% endif %} ;;
{% endmacro %}

{% macro counted_sum(shift) %}
    SET LR5 CR0 ;;
    INC LR5 {{ full }} ;;
sum_{{ shift }}:
    DEC LR5 1 ;;
    {{ sum_row(shift, false) }}
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR6 CR0 ;;
sum_k:
{% for shift in ([0, 64] if rem else [0]) %}
    {% if full %}
    {{ counted_sum(shift) }}
    {% endif %}
    {% if rem %}{{ sum_row(shift, true) }}{% endif %}
{% endfor %}
    INC LR6 {{ 2 if rem else 1 }} ;;
    BLT.S LR6 {{ cr.out0_d2 }} sum_k ;;

// Gather each contiguous output row from the k-major sums.
{% macro segment(start, count, endrow, tag) %}
    {% if start == 0 %}SET LR3 LR9 ;;{% endif %}
    LD.MULT R0 LR3 {{ cr.sums }} ; SET LR12 CR0 ;;
    {% if count > 1 %}
    {% if count > 2 %}INC LR12 {{ count-2 }} ;;{% endif %}
gather_{{ tag }}:
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.scalar }}.H ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR2 1 ; ADD LR3 LR3 {{ cr.step }} ; LD.MULT R0 LR3 {{ cr.sums }} ; DEC LR12 1 ; BLT.S LR0 LR12 gather_{{ tag }} ;;
    {% endif %}
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.scalar }}.H ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR2 1 {% if start + count < d %}; ADD LR3 LR3 {{ cr.step }}{% endif %}{% if endrow %}; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1{% endif %} ;;
    {% if endrow %}INC LR1 1 ; SET LR2 CR0 ;; DEC LR2 1 ;;{% endif %}
{% endmacro %}

    SET LR1 CR0 ; SET LR10 CR0 ;;
batch:
    SET LR8 LR10 ; SET LR9 CR0 ; SET LR11 CR0 ;;
    SET LR2 CR0 ;; DEC LR2 1 ;;
block:
{% for j in range(period) %}
    {% set n = [128-j*d%128,d] | min %}
    {{ segment(0, n, (j*d+n)%128 == 0, j ~ '_0') }}
    {% if d > n %}
        {% set n2 = [128,d-n] | min %}
        {{ segment(n, n2, n2 == 128, j ~ '_1') }}
        {% if d > n+n2 %}{{ segment(n+n2, d-n-n2, false, j ~ '_2') }}{% endif %}
    {% endif %}
    INC LR8 {{ a }} ;;
    BLT.S LR8 LR13 col_{{ j }} ;;
    DEC LR8 128 ; INC LR9 1 ;;
col_{{ j }}:
{% endfor %}
    INC LR11 {{ period }} ;;
    BLT.S LR11 LR15 block ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ lr.out0_d0 }} batch ;;
    HALT ;;
