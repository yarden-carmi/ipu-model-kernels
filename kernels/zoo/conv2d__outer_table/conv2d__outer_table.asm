{# Inherited spatial output accumulator and centered LUT sweep. Each
   pixel now aggregates channel chunks from a channel-major source row. #}
{% set rank4 = h > 1 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set ib = (cin + 127) // 128 %}
{% set taps_y = kh if rank4 else kw %}
{% set taps_x = kw if rank4 else 1 %}
{% set samples = 16 %}
{% set paired = not rank4 and out0_d2 >= 2 %}

{% macro dot(n) %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
    {% for c in range(n) %}
    LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}} ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}} ; INC LR11 1 ; INC LR10 1
    {% if not loop.last %}; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro paired_dot(n) %}
    # Both pixels consume each weight before it is replaced. After the
    # prologue, every operand load is issued alongside a multiply.
    ADD LR8 LR10 {{cr.steps}} ; SET LR9 LR6 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
    INC LR9 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    {% for c in range(n) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}} ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR15 ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR9 {{ds}} ; INC LR8 1 ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR6 {{ds}}{% if not loop.last %} ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.in0}} LR0{% endif %} ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR9 {{ds}} ; INC LR11 1{% if not loop.last %} ; LD.MULT R0 LR11 {{cr.weights}}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro store(lanes) %}
    SET LR10 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    {% if act_out0 == 'gelu' %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{lanes}} {{oq}} {{cr.out0}} LR1 ;;
    {% else %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}} ;;
    {% for i in range(samples) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{lanes}} {{oq}} {{cr.samples}} LR10
    {% if i %}; INC LR10 1{% endif %}
    {% if loop.first or loop.last %}; INC LR12 1 ; LD.MULT R0 LR12 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    SET LR10 CR0 ; LD.MULT.CYCLIC LR0 {{cr.samples}} LR0 ;;
    {% for i in range(samples) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
    {% if not loop.last %}; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0
    {% else %}; ACTIVATE.QUANTIZE identity {{lanes}} {{oq}} {{cr.out0}} LR1{% endif %} ;;
    {% endfor %}
    {% endif %}
    INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
    INC LR2 4 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
channel:
    SET LR3 CR0 ; SET LR4 CR0 ;;
    {% if rank4 and padding %}DEC LR4 {{padding*ib}} ;;{% endif %}
column:
    SET LR5 CR0 ; SET LR7 LR4 ;;
    {% if padding %}SUB LR7 LR7 LR14 ;;{% endif %}
row:
    SET LR6 CR0 ; LD.MULT.CYCLIC LR2 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ;;
pixel:
    SET LR11 LR2 ;;
    {% if paired %}
    # Pair interior pixels only when both fit in this accumulator row.
    SET LR8 LR5 ; SET LR9 LR6 ; INC LR11 1 ;;
    {% set reach = stride + kw - 1 - padding %}
    {{'INC' if reach >= 0 else 'DEC'}} LR8 {{reach | abs}} ; INC LR9 1 ;;
    BGE.S LR9 LR15 single_pixel ;;
    BGE.S LR8 {{cr.idims}}.L single_pixel ;;
    {% if padding %}
    SET LR8 LR5 ;;
    DEC LR8 {{padding}} ;;
    BLT.S LR8 CR0 single_pixel ;;
    {% endif %}
    SET LR10 LR7 ;;
    {{paired_dot(kw * ib)}}
    INC LR6 2 ; INC LR5 {{2*stride}} ; INC LR7 {{2*stride*ib}} ; B pixel_done ;;
single_pixel:
    SET LR11 LR2 ;;
    {% endif %}
    {% if not rank4 and not padding %}
    INC LR11 1 ; SET LR10 LR7 ;;
    {{dot(kw * ib)}}
    {% else %}
    SET LR8 LR5 ; SET LR9 LR7 ; INC LR11 1 ;;
    {% if padding %}DEC LR8 {{padding}} ;;{% endif %}
    {% if rank4 %}
    SET LR12 CR0 ;;
    INC LR12 {{kh}} ;;
vertical_tap:
    {% endif %}
    {% for y in range(1 if rank4 else taps_y) %}
    {% if padding %}
    BLT.S LR8 CR0 skip_y{{y}} ;;
    BGE.S LR8 {{cr.idims}}.L skip_y{{y}} ;;
    {% endif %}
    {% if rank4 %}SET LR13 LR3 ;;{% if padding %}DEC LR13 {{padding}} ;;{% endif %}{% endif %}
    SET LR10 LR9 ;;
    {% for x in range(taps_x) %}
    {% set tag = y ~ '_' ~ x %}
    {% if rank4 and padding %}
    BLT.S LR13 CR0 skip_x{{tag}} ;;
    BGE.S LR13 {{cr.idims}}.H skip_x{{tag}} ;;
    {% endif %}
    {{dot(ib)}}
    {% if rank4 and padding %}
    B next_{{tag}} ;;
skip_x{{tag}}:
    INC LR11 {{2*ib}} ; INC LR10 {{ib}} ;;
next_{{tag}}:
    {% endif %}
    {% if rank4 and not loop.last %}INC LR13 1 ;;{% endif %}
    {% endfor %}
    {% if padding %}
    B next_y{{y}} ;;
skip_y{{y}}:
    INC LR11 {{2*ib*taps_x}} ;;
next_y{{y}}:
    {% endif %}
    {% if rank4 %}
    ADD LR9 LR9 {{cr.pitch}} ; INC LR8 1 ; DEC LR12 1 ; BLT.S CR0 LR12 vertical_tap ;;
    {% elif not loop.last %}ADD LR9 LR9 {{cr.pitch}} ; INC LR8 1 ;;{% endif %}
    {% endfor %}
    {% endif %}
    INC LR6 1 ; INC LR5 {{stride}} ; ADD LR7 LR7 {{cr.steps}} ;;
    {% if paired %}pixel_done:{% endif %}
    BGE.S LR5 {{cr.limits}}.L activate_tail ;;
    BLT.S LR6 LR15 pixel ;;
    {{store(ds)}}
    B row ;;
activate_tail:
    {{store(cr.ds_pair ~ '.H')}}
    {% if rank4 %}
    INC LR3 {{stride}} ; INC LR4 {{stride*ib}} ;;
    BLT.S LR3 {{cr.limits}}.H column ;;
    {% endif %}
    ADD LR2 LR2 {{cr.weight_block}} ;;
    BLT.S LR2 {{cr.weight_end}} channel ;;
    HALT ;;
