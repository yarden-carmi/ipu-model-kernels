{% set stride = out0_d0 * out0_d1 % in0_d2 %}
{% if out0_d0 == 4 and in1_d0 == 4 and out0_d1 == in1_d1 and out0_d1 % 32 == 0 and in0_d2 == 3 * 64 and out0_d2 == in0_d2 %}
{# For each fixed c, a block of sixteen b values is a contiguous 64-lane span in both inputs. #}
    SET LR2 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR1 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
sum_tile:
    SET LR10 CR0 ; SET LR11 LR6 ; SET LR12 LR14 ;;
    SET LR15 CR0 ;;
sum_divide:
    BLT.S LR11 {{ cr.in0_d2 }} sum_dispatch ;;
    DEC LR11 192 ; INC LR10 2 ; B sum_divide ;;
sum_dispatch:
    BEQ LR11 CR0 sum_0 ; DEC LR11 64 ;;
    BEQ LR11 CR0 sum_1 ;;
    INC LR10 1 ; B sum_2 ;;
{% macro sum_phase(p) %}
    {% set next = (p + stride // 64) % 3 %}
    {% set dr = 2 * ((p + stride // 64) // 3) + (1 if next == 2 else 0) - (1 if p == 2 else 0) %}
sum_{{ p }}:
    SET LR11 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR2 ;;
    {% if p == 1 %} INC LR11 64 ;; {% endif %}
    MULT.RC.VE LR11 CR1 0 LR2 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR2 ; ADD LR10 LR10 {{ cr.stride_rows }} ;;
    MULT.RC.VE LR13 CR1 0 LR2 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.tiles }} LR1 ; INC LR15 1 ;;
    INC LR1 1 ; INC LR12 {{ in1_d1 // 32 }} ; {% if dr > 0 %} INC LR10 {{ dr }} ; {% elif dr < 0 %} DEC LR10 {{ -dr }} ; {% endif %} BLT.S LR15 {{ cr.out0_d2 }} sum_{{ next }} ;;
{% endmacro %}
{% for p in range(3) %}
    {# All phases share the tile epilogue. #}
    {{ sum_phase(p) }}
    B sum_tile_done ;;
{% endfor %}
sum_tile_done:
    INC LR6 64 ; INC LR7 16 ; BEQ LR13 CR0 sum_second_half ;;
    SET LR13 CR0 ; INC LR14 1 ; BLT.S LR7 {{ cr.out0_d1 }} sum_tile ;;
    B transpose_begin ;;
sum_second_half:
    INC LR13 64 ; B sum_tile ;;

{# Transpose blocks of 16 c values by 8 adjacent lanes; each scratch row contains eight contiguous strips. #}
transpose_begin:
    SET LR10 CR0 ; SET LR11 LR0 ; SET LR12 CR0 ;;
transpose_tile:
    SET LR13 CR0 ;;
transpose_group:
    SET LR14 LR10 ; SET LR15 CR0 ;;
transpose_strip:
    LD.MULT R0 LR14 {{ cr.tiles }} ;;
{% for c in range(16) %}
    MULT.VE LR2 CR1 0 LR2 CR15.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD4 LRD8 0 ;
    {% if c %} ADDBI LRD8 1 ; {% endif %}
    {% if not loop.last %}
    INC LR14 1 ; LD.MULT R0 LR14 {{ cr.tiles }} ;;
    {% else %}
    INC LR14 1 ; INC LR15 16 ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.tiles }} LR11 ;;
    {% endif %}
{% endfor %}
    ADDBI LRD8 -15 ; INC LR11 1 ; BLT.S LR15 {{ cr.out0_d2 }} transpose_strip ;;
    ADDBI LRD4 8 ; INC LR13 1 ; SET LR15 LR2 ;;
    INC LR15 8 ;; 
    BLT.S LR13 LR15 transpose_group ;;
    ADDBI LRD4 -64 ; ADD LR10 LR10 {{ cr.out0_d2 }} ;;
    BLT.S LR10 LR0 transpose_tile ;;

{# Read the strips back in output order, with a paired b row for each set of four planes. #}
    SET LR10 LR0 ; SET LR11 CR0 ; SET LR12 LR3 ;;
    SET LR8 LR4 ; SET LR9 LR5 ; DEC LR12 1 ;;
emit_group:
{% macro emit_chunk(n, last, channel) %}
    SET LR6 LR8 ; SET LR7 LR9 ;
    {% if last %} INC LR13 1 ;
    {% elif channel % 4 == 0 %} SET LR13 LR11 ;
    {% else %} ADD LR13 LR13 LR12 ; {% endif %}
    {% if not last %} LD.MULT R0 LR10 {{ cr.tiles }} ;
    {% else %} LD.MULT R0 LR15 {{ cr.tiles }} ; {% endif %} ;;
{% for j in range(n // 8) %}
    MULT.VE LR2 CR1 0 LR2 CR15.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;
    {% if j % 2 == 1 %} ADDBI LRD4 8 ; INC LR15 1 ; {% if not loop.last %} LD.MULT R0 LR15 {{ cr.tiles }} ; {% endif %}
    {% elif j or last %} ADDBI LRD4 -8 ;
    {% else %}
        SET LR15 LR10 ;
    {% endif %}
    {% if j %} ADDBI LRD6 8 ; {% endif %}
    {% if loop.last %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail ~ '.L' if last else 'CR15.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;
    {% endif %} ;;
{% endfor %}
{% endmacro %}
{% for channel in range(8) %}
    {% if channel == 4 %} INC LR11 2 ;; {% endif %}
    {{ emit_chunk(128, false, channel) }}
    {{ emit_chunk(out0_d2 - 128, true, channel) }}
    ADDBI LRD4 {{ -120 if loop.last else 8 }} ;;
{% endfor %}
    INC LR11 2 ; INC LR10 {{ out0_d2 // 16 }} ;;
    BLT.S LR11 LR3 emit_group ;;
    HALT ;;
{% else %}
{% set group = 128 if in0_d2 % 128 == 0 and stride % 128 == 0 else
                64 if in0_d2 % 64 == 0 and stride % 64 == 0 else
                32 if in0_d2 % 32 == 0 and stride % 32 == 0 else
                16 if in0_d2 % 16 == 0 and stride % 16 == 0 else
                 8 if in0_d2 % 8 == 0 and stride % 8 == 0 else 1 %}
{% set phases = in0_d2 // group %}
{% set periodic = in0_d2 <= 256 and phases <= 16 and
    out0_d0 * (phases * 5 + 40) < 500 and
    ((out0_d0 * out0_d1 + in0_d2 - 1) // in0_d2) * ((in0_d2 + 127) // 128) < 255 %}
{% macro advance(reg, delta) %}
    {% if delta > 0 %} INC {{ reg }} {{ delta }} ;
    {% elif delta < 0 %} DEC {{ reg }} {{ -delta }} ;
    {% endif %}
{% endmacro %}
{% macro plane(a) %}
    {# in1 packs (d1, d0) into lanes and steps through d2 in memory. #}
    {% set in1_step = (in1_d1 + 128 // in1_d0 - 1) // (128 // in1_d0) %}
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR13 CR0 ;;
    SET LR12 CR0 ; INC LR10 {{ a }} ;;
    INC LR12 {{ a + (128 if periodic else 0) }} ;;
row_{{ a }}:
    SET LR2 CR0 ; SET LR3 LR10 ; SET LR11 LR13 ;;
divide_{{ a }}:
    BLT.S LR3 {{ cr.in0_d2 }} divided_{{ a }} ;;
    SUB LR3 LR3 {{ cr.in0_d2 }} ; INC LR2 {{ (in0_d2 + 127) // 128 }} ; B divide_{{ a }} ;;
divided_{{ a }}:
{% if periodic %}
    // Each phase has a fixed padded-row and lane delta. The lane remainder
    // within a phase is invariant, so dispatch only at the start of a chunk.
    SET LR4 {{ cr.out0_d2 }} ;;
chunk_{{ a }}:
    SET LR7 LR4 ; BLT.S LR4 LR14 sized_{{ a }} ;;
    SET LR7 LR14 ;;
sized_{{ a }}:
    SUB LR4 LR4 LR7 ; DEC LR7 2 ; SET LR6 CR0 ;;
    DEC LR6 1 ; SET LR5 CR0 ;;
    INC LR5 {{ group }} ;;
{% for p in range(phases) %}
    {% if not loop.last %}
    BLT.S LR3 LR5 enter_{{ a }}_{{ p }} ; INC LR5 {{ group }} ;;
    {% else %}
    B enter_{{ a }}_{{ p }} ;;
    {% endif %}
{% endfor %}
{% for p in range(phases) %}
    {% set col = p * group %}
    {% set next = (col + stride) % in0_d2 %}
    {% set dr = ((out0_d0 * out0_d1 + col) // in0_d2) * ((in0_d2 + 127) // 128) + next // 128 - col // 128 %}
enter_{{ a }}_{{ p }}:
    {% if col >= 128 %}
    INC LR2 {{ col // 128 }} ; DEC LR3 {{ col // 128 * 128 }} ;;
    {% endif %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR5 LR3 ;;
phase_{{ a }}_{{ p }}:
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; {{ advance('LR2', dr) }} {{ advance('LR3', next % 128 - col % 128) }} LD.MULT R1 LR11 {{ cr.in1 }} ; INC LR6 1 ; BEQ LR6 LR7 exit_{{ a }}_{{ next // 128 }} ;;
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR5 LR3 ; INC LR11 {{ in1_step }} ; B phase_{{ a }}_{{ next // group }} ;;
{% endfor %}
{% for page in range((in0_d2 - 1) // 128, -1, -1) %}
exit_{{ a }}_{{ page }}:
    {% if page %}
    DEC LR2 {{ page }} ; INC LR3 {{ page * 128 }} ; B exit_{{ a }}_0 ;;
    {% endif %}
{% endfor %}
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR11 {{ in1_step }} ; BEQ LR4 CR0 final_{{ a }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; B chunk_{{ a }} ;;
{% else %}
    {# The load sees LR11 after the increment in the first MULT word. #}
    SET LR7 CR0 ; SET LR6 CR0 ; DEC LR11 {{ in1_step }} ;;
element_{{ a }}:
    SET LR4 LR2 ; SET LR5 LR3 ;;
lane_divide_{{ a }}:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR5 LR14 lane_ready_{{ a }} ;;
    SUB LR5 LR5 LR14 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} {% if in0_d2 > 256 %}; B lane_divide_{{ a }}{% endif %} ;;
lane_ready_{{ a }}:
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; LD.MULT R0 LR11 {{ cr.in1 }} ; ADD LR2 LR2 {{ cr.stride_rows }} ; ADD LR3 LR3 LR1 ; INC LR11 {{ in1_step }} ;;
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR7 1 ; BLT.S LR3 {{ cr.in0_d2 }} no_carry_{{ a }} ;;
    SUB LR3 LR3 {{ cr.in0_d2 }} ; INC LR2 {{ (in0_d2 + 127) // 128 }} ;;
no_carry_{{ a }}:
    INC LR6 1 ; BEQ LR7 {{ cr.out0_d2 }} final_{{ a }} ;;
    BLT.S LR6 LR14 element_{{ a }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; SET LR6 CR0 ; B element_{{ a }} ;;
{% endif %}
final_{{ a }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ;;
    INC LR10 {{ out0_d0 }} ; INC LR9 1 ; INC LR12 {{ in1_d0 }} ;;
    {% if in1_d1 > 128 // in1_d0 %}
    BLT.S LR12 LR15 packed_ready_{{ a }} ;;
    DEC LR12 {{ (128 // in1_d0) * in1_d0 }} ; INC LR13 1 ;;
packed_ready_{{ a }}:
    {% endif %}
    BLT.S LR9 {{ cr.out0_d1 }} row_{{ a }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; INC LR14 128 ;;
    INC LR15 {{ (128 // in1_d0) * in1_d0 }} ;;
{% if periodic %}
    ADD LR15 LR15 LR14 ;;
{% endif %}
{% for a in range(out0_d0) %}
    {{ plane(a) }}
{% endfor %}
    HALT ;;
{% endif %}
