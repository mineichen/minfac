# Lightweight Inversion Of Control

```rust
use {minfac::{Registered, ServiceCollection}};

let mut collection = ServiceCollection::new();
collection
    .with::<Registered<u8>>()
    .register(|byte| byte as i16 * 2);
collection.register(|| 1u8);
let provider = collection.build().expect("Configuration is valid");

assert_eq!(Some(2i16), provider.get::<i16>());

```

# Usage

## Services

The primary API entrypoint is [`ServiceCollection`] (later refered as "`SC`"). Create one with [`ServiceCollection::new`].

An `SC` is a collection of "Services". To add a service to an `SC`, use one of the following methods:

- [`ServiceCollection::register()`] takes a “service factory” (sometimes “registrar”) that returns a service. It will be called every time the service is requested.
- [`ServiceCollection::register_instance()`] takes a value. It will `.clone()` this value each time the service is requested.
- [`ServiceCollection::register_shared()`] takes a factory returning an `Arc`. It will call the factory only once, then `.clone()` the `Arc` every time the service is requested.

```rust
use std::{sync::{Arc, Mutex}, path::PathBuf};
use minfac::ServiceCollection;

#[derive(Default, Clone)]
struct MyService(Arc<Mutex<PathBuf>>);

fn register(c: &mut ServiceCollection) {
    c.register_instance(MyService::default());

    let arbitrary_tuple = ("some str", 0x80082_i32);
    c.register_instance(arbitrary_tuple);

    // equivalent
    c.register(|| MyService::default());
    c.register(MyService::default);

    c.register_shared(|| Arc::new(MyService::default()));
}
```

Note that service factories must not capture environment. This is to ensure all dependencies are explicity accessed through the DI, to check them.

⚠️ The following will fail to compile:

```rust,compile_fail
use std::{sync::{Arc, Mutex}, path::PathBuf};
use minfac::ServiceCollection;

#[derive(Default, Clone)]
struct MyService(Arc<Mutex<PathBuf>>);

fn register(c: &mut ServiceCollection) {
    let path = Arc::new(Mutex::new(PathBuf::try_from("./wobbling/help.html").unwrap()));
    c.register(move || MyService(path));
}
```

## Dependencies

Instead of capturing environment in a closure, you should declare dependencies as input to your service factories.

Define a service that itself needs other services with [`with`][ServiceCollection::with]:

```rust
# mod foolib { pub struct Wobbler; pub struct Shaker; }
use minfac::{Registered, ServiceCollection};
use foolib::{Wobbler, Shaker};

// In short: Quacker is a service that depends on two other services: Wobbler and Shaker.
struct Quacker(Wobbler, Shaker);

fn register(c: &mut ServiceCollection) {
    c.with::<(Registered<Wobbler>, Registered<Shaker>)>().register(|(wobbler, shaker)| {
        // This function takes as argument a `(Wobbler, Shaker)`
        // And returns a service that depends on `Wobbler` and `Shaker`
        Quacker(wobbler, shaker)
    });
}
```

Alternatively, use [`ServiceCollection::register_with`]:

```rust
# mod foolib { pub struct Wobbler; pub struct Shaker; }
use minfac::{Registered, ServiceCollection};
use foolib::{Wobbler, Shaker};

struct Quacker(Wobbler, Shaker);

fn register(c: &mut ServiceCollection) {
    c.register_with((|(wobbler, shaker): (Registered<Wobbler>, Registered<Shaker>)| {
        Quacker(wobbler.0, shaker.0)
    }) as fn(_) -> _);
}
```

Specify a [`Resolvable`] as type parameter to [`with`][ServiceCollection::with] to declare your dependencies. Any of the following is [`Resolvable`]:

- A tuple of 0, 2, 3, or 4 [`Resolvable`]
- [`Registered<T>`] where `T` is any type
- [`AllRegistered<T>`] where `T` is any type
- [`WeakServiceProvider`]

To depend on more than 4 [`Resolvable`]s, you can nest tuples. For example:

```rust
# mod foolib { pub struct Quacker;pub struct Wobbler; pub struct Shaker; pub struct Flux; pub struct Flax; pub struct Blox; pub struct Blix; pub struct Flix; pub struct Flox; }
use minfac::{Registered, ServiceCollection};
use foolib::*;

fn register(c: &mut ServiceCollection) {
    c.with::<(
        (Registered<Wobbler>, Registered<Shaker>, Registered<Quacker>),
        (Registered<Flux>, Registered<Flax>, Registered<Blox>),
        (Registered<Blix>, Registered<Flix>, Registered<Flox>),
    )>().register(|(
        (wobbler, shaker, quacker),
        (flux, flax, blox),
        (blix, flix, flox),
    )| {
        // Return another service that has all of those dependencies.
    });
}
```

## Providers

[`ServiceProvider`] ("`SP`") allows accessing services registered in an `SC`. To convert an `SC` to a `SP`, use [`ServiceCollection::build`].

`build` checks for missing dependencies in registered services and cyclic dependencies.

Once you have an `SP`, use the various [`ServiceProvider`] methods to access the services registered within.

### Provider factories

[`ServiceCollection::build_factory`] creates a [`ServiceProviderFactory`] (`SPF`). `SPF` uses the `SC` as a base, and allows building distinct `SP` with [`ServiceProviderFactory::build`], passing an additional dependency that may be distinct per built `SP`s.

[ServiceCollection::with]: https://docs.rs/minfac/latest/minfac/struct.GenericServiceCollection.html#method.with
[`Resolvable`]: https://docs.rs/minfac/latest/minfac/trait.Resolvable.html
[`ServiceCollection::build_factory`]: https://docs.rs/minfac/latest/minfac/struct.GenericServiceCollection.html#method.build_factory
[`ServiceCollection::build`]: https://docs.rs/minfac/latest/minfac/struct.GenericServiceCollection.html#method.build
[`ServiceCollection::new`]: https://docs.rs/minfac/latest/minfac/struct.GenericServiceCollection.html#method.new
[`ServiceCollection::register()`]: https://docs.rs/minfac/latest/minfac/struct.GenericServiceCollection.html#method.register
[`ServiceCollection::register_instance()`]: https://docs.rs/minfac/latest/minfac/struct.GenericServiceCollection.html#method.register_instance
[`ServiceCollection::register_shared()`]: https://docs.rs/minfac/latest/minfac/struct.GenericServiceCollection.html#method.register_shared
[`ServiceCollection::register_with`]: https://docs.rs/minfac/latest/minfac/struct.GenericServiceCollection.html#method.register_with
[`ServiceCollection`]: https://docs.rs/minfac/latest/minfac/struct.GenericServiceCollection.html
[`ServiceProviderFactory::build`]: https://docs.rs/minfac/latest/minfac/struct.ServiceProviderFactory.html#method.build
[`ServiceProviderFactory`]: https://docs.rs/minfac/latest/minfac/struct.ServiceProviderFactory.html
[`ServiceProvider`]: https://docs.rs/minfac/latest/minfac/struct.ServiceProvider.html
[`WeakServiceProvider`]: https://docs.rs/minfac/latest/minfac/struct.WeakServiceProvider.html
[`Registered<T>`]: https://docs.rs/minfac/latest/minfac/struct.Registered.html
[`AllRegistered<T>`]: https://docs.rs/minfac/latest/minfac/struct.AllRegistered.html

# Features

- Register Types/Traits which are not part of your crate (e.g. std::\*). No macros needed.
- Service registration from separately compiled dynamic libraries. see `examples/distributed_simple` for more details
- Lightweight: No external dependencies
- Transient services are retrieved as `T` without any additional frills, SharedServices as `Arc<T>`
- Inheritance instead of scoped services (Service requests can be delegated to parent `ServiceProvider`s)
- Service discovery, (`provider.get_all::<MyService>()` returns an iterator, which lazily generates all registered `MyService` instances)
- Fail fast. When building a `ServiceProvider` all registered services are checked to
  - have all dependencies
  - contain no dependency-cycles
- Common pitfalls of traditional IOC are prevented by design
  - Singleton services cannot reference scoped services, as scoped services don't exist
  - Shared services cannot outlive their `ServiceProvider` (checked at runtime when debug_assertions are enabled)
- `ServiceProvider` implements Send+Sync and is threadsafe without using locks

Visit the examples/documentation for more details


## Required Tasks for stable release

✅ Transient services - New instance per request  
✅ Shared services - Shared instance per ServiceProvider  
✅ Instance services - Shared instance per ServiceProviderFactory

✅ ServiceProviderFactory for creating ServiceProvider's with minimal overhead  
✅ ServiceProviderFactory inherit services from ServiceProvider  
⬜ ServiceProviderFactory inherit services from other ServiceProviderFactory

✅ Replaceable strategy for service identification (TypeIds might change between rust versions)  
✅ Recursive dependencies check  
✅ Missing dependencies check  
⬜ Make all structs FFI-Safe  
⬜ Remove global Error handler. Use transition from ServiceCollection to ServiceProvider to replace default Error-Hander
