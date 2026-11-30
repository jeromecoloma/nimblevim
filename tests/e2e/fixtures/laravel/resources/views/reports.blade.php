<x-layouts.app>
    @foreach ($totals as $month => $total)
        <p>{{ $month }}: {{ $total }}</p>
    @endforeach
</x-layouts.app>
